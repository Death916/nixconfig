# modules/nixos/orac/litellm.nix
# LiteLLM gateway on orac: Hindsight LLM (extract-oc -> extract-cc) and
# MinusPod Whisper transcription (gemini-transcribe, groq-whisper spare).
# Secrets live in /etc/nixos/secrets/litellm.env (root 0600).
#
# LiteLLM's Gemini transcription returns verbose_json with a top-level `words`
# array and no `segments`; MinusPod builds segments only from `segments`.
# Upstream issue: BerriAI/litellm#59411. Until that lands, a small bridge on
# :4001 forwards /v1/audio/transcriptions to LiteLLM and synthesizes segments
# from words when `segments` is absent.

{ pkgs, ... }:
let
  transcribeBridge = pkgs.writeText "minuspod-transcribe-bridge.py" ''
    import json
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
    import urllib.error
    import urllib.request

    UPSTREAM = "http://127.0.0.1:4000"
    GAP_S = 0.8
    MAX_WORDS = 40
    MAX_SPAN_S = 20.0


    def build_segments(words):
        segs = []
        cur = []

        def flush():
            if not cur:
                return
            segs.append({
                "start": cur[0].get("start", 0),
                "end": cur[-1].get("end", 0),
                "text": " ".join(str(w.get("word") or "") for w in cur).strip(),
                "words": [{"word": w.get("word"), "start": w.get("start"), "end": w.get("end")} for w in cur],
            })

        for w in words:
            s = w.get("start") or 0
            e = w.get("end") or 0
            if cur and (
                s - (cur[-1].get("end") or 0) >= GAP_S
                or len(cur) >= MAX_WORDS
                or e - (cur[0].get("start") or 0) > MAX_SPAN_S
            ):
                flush()
                cur = []
            cur.append(w)
        flush()
        return segs


    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_POST(self):
            length = int(self.headers.get("Content-Length") or 0)
            body = self.rfile.read(length) if length else b""
            headers = {
                k: v
                for k, v in self.headers.items()
                if k.lower() in ("authorization", "content-type", "content-length", "accept")
            }
            req = urllib.request.Request(
                UPSTREAM + self.path, data=body, headers=headers, method="POST"
            )
            try:
                with urllib.request.urlopen(req, timeout=300) as r:
                    status = r.status
                    data = r.read()
                    ctype = r.headers.get("Content-Type", "application/json")
            except urllib.error.HTTPError as err:
                status = err.code
                data = err.read()
                ctype = "application/json"
            except Exception as err:
                status = 502
                data = json.dumps({"error": str(err)}).encode()
                ctype = "application/json"

            if status == 200 and "json" in (ctype or ""):
                try:
                    payload = json.loads(data)
                    if isinstance(payload, dict) and not payload.get("segments") and payload.get("words"):
                        payload["segments"] = build_segments(payload["words"])
                        data = json.dumps(payload).encode()
                except Exception:
                    pass

            self.send_response(status)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)


    if __name__ == "__main__":
        ThreadingHTTPServer(("0.0.0.0", 4001), Handler).serve_forever()
  '';
in
{
  services.litellm = {
    enable = true;
    # Consumers are docker containers: MinusPod on the default bridge
    # (gateway 172.17.0.1), Hindsight on hermes_net (gateway 172.23.0.1).
    host = "0.0.0.0";
    port = 4000;
    environmentFile = "/etc/nixos/secrets/litellm.env";

    settings = {
      general_settings.master_key = "os.environ/LITELLM_MASTER_KEY";

      model_list = [
        {
          model_name = "extract-oc";
          litellm_params = {
            model = "openai/deepseek-v4.1-flash";
            api_base = "https://opencode.ai/zen/go/v1";
            api_key = "os.environ/OPENCODE_GO_API_KEY";
            extra_headers = {
              "x-opencode-session" = "litellm";
            };
          };
        }
        {
          model_name = "extract-cc";
          litellm_params = {
            model = "openai/deepseek/deepseek-v4.1-flash";
            api_base = "https://api.commandcode.ai/provider/v1";
            api_key = "os.environ/COMMANDCODE_API_KEY";
          };
        }
        {
          model_name = "gemini-transcribe";
          litellm_params = {
            model = "gemini/gemini-3.5-transcribe";
            api_key = "os.environ/GEMINI_API_KEY";
          };
          model_info.mode = "audio_transcription";
        }
        {
          model_name = "groq-whisper";
          litellm_params = {
            model = "groq/whisper-large-v3-turbo";
            api_key = "os.environ/GROQ_API_KEY";
          };
          model_info.mode = "audio_transcription";
        }
      ];

      router_settings = {
        fallbacks = [
          { extract-oc = [ "extract-cc" ]; }
          { gemini-transcribe = [ "groq-whisper" ]; }
        ];
        num_retries = 1;
        allowed_fails = 1;
        cooldown_time = 60;
      };

      litellm_settings = {
        request_timeout = 180;
        drop_params = true;
      };
    };
  };

  systemd.services.minuspod-transcribe-bridge = {
    description = "Forward MinusPod transcription to LiteLLM and add segments";
    wantedBy = [ "multi-user.target" ];
    after = [ "litellm.service" ];
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python3 ${transcribeBridge}";
      DynamicUser = true;
      Restart = "always";
      RestartSec = "2s";
    };
  };

  # Containers reach the host through their bridge gateway IPs. tailscale0
  # is already trusted, so the tailnet can reach these ports too.
  networking.firewall.extraInputRules = ''
    ip saddr 172.16.0.0/12 tcp dport { 4000, 4001 } accept
  '';
}
