# modules/nixos/orac/litellm.nix
# LiteLLM gateway on orac: Hindsight LLM (extract-oc -> extract-cc) and
# MinusPod Whisper transcription (gemini-transcribe, groq-whisper spare).
# Secrets live in /etc/nixos/secrets/litellm.env (root 0600).
#
# Both run as containers on hermes_net and publish on the tailscale IP, the
# same pattern as hindsight (100.64.0.3:8888). Containers reach published
# ports over docker's DNAT, so the host firewall stays untouched.
#   Hindsight  -> http://litellm:4000/v1 (hermes_net) or http://100.64.0.3:4000/v1
#   MinusPod   -> http://100.64.0.3:4001/v1
#
# LiteLLM's Gemini transcription returns verbose_json with a top-level `words`
# array and no `segments`; MinusPod builds segments only from `segments`.
# Upstream issue: BerriAI/litellm#59411. Until that lands, transcribe-bridge
# forwards /v1/audio/transcriptions to LiteLLM and synthesizes segments from
# words when `segments` is absent.

{ pkgs, ... }:
let
  litellmConfig = (pkgs.formats.yaml { }).generate "litellm-config.yaml" {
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

  transcribeBridge = pkgs.writeText "minuspod-transcribe-bridge.py" ''
    import json
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
    import urllib.error
    import urllib.request

    UPSTREAM = "http://litellm:4000"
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

        def _forward(self, method, body=None, req_headers=None):
            headers = {
                k: v
                for k, v in (req_headers or self.headers).items()
                if k.lower() in ("authorization", "content-type", "content-length", "accept")
            }
            req = urllib.request.Request(
                UPSTREAM + self.path, data=body, headers=headers, method=method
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
            return status, data, ctype

        def _reply(self, status, data, ctype):
            self.send_response(status)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            # MinusPod's offline-queue probe GETs /v1/models to decide whether
            # the whisper service is reachable.
            status, data, ctype = self._forward("GET")
            self._reply(status, data, ctype)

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
  virtualisation.oci-containers.containers = {
    litellm = {
      image = "ghcr.io/berriai/litellm:main-stable";
      pull = "always";

      volumes = [ "${litellmConfig}:/app/config.yaml:ro" ];

      cmd = [
        "--config"
        "/app/config.yaml"
        "--host"
        "0.0.0.0"
        "--port"
        "4000"
        "--num_workers"
        "1"
      ];

      ports = [ "100.64.0.3:4000:4000/tcp" ];

      extraOptions = [
        "--network=hermes_net"
        "--network-alias=litellm"
        # String (not environmentFiles) so the secret file is not copied to /nix/store.
        "--env-file=/etc/nixos/secrets/litellm.env"
      ];

      log-driver = "journald";
    };

    transcribe-bridge = {
      image = "docker.io/library/python:3.12-alpine";
      pull = "always";

      volumes = [ "${transcribeBridge}:/bridge.py:ro" ];

      cmd = [
        "python3"
        "/bridge.py"
      ];

      ports = [ "100.64.0.3:4001:4001/tcp" ];

      extraOptions = [
        "--network=hermes_net"
        "--network-alias=transcribe-bridge"
      ];

      log-driver = "journald";
    };
  };

  systemd.services."docker-litellm" = {
    after = [ "docker-network-hermes_net.service" ];
    requires = [ "docker-network-hermes_net.service" ];
    partOf = [ "docker-compose-hermes-server-root.target" ];
    wantedBy = [ "docker-compose-hermes-server-root.target" ];
  };

  systemd.services."docker-transcribe-bridge" = {
    after = [
      "docker-network-hermes_net.service"
      "docker-litellm.service"
    ];
    requires = [
      "docker-network-hermes_net.service"
      "docker-litellm.service"
    ];
    partOf = [ "docker-compose-hermes-server-root.target" ];
    wantedBy = [ "docker-compose-hermes-server-root.target" ];
  };
}
