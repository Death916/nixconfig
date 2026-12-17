# modules/nixos/orac/litellm.nix
# LiteLLM gateway on orac: Hindsight LLM (extract-oc -> extract-cc) and
# MinusPod Whisper transcription (gemini-transcribe, groq-whisper spare).
# Secrets live in /etc/nixos/secrets/litellm.env (root 0600).

{ ... }:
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

      litellm_settings.request_timeout = 180;
    };
  };

  # Containers reach the host through their bridge gateway IPs. tailscale0
  # is already trusted, so the tailnet can reach :4000 too.
  networking.firewall.extraInputRules = ''
    ip saddr 172.16.0.0/12 tcp dport 4000 accept
  '';
}
