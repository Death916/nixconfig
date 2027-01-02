{
  config,
  pkgs,
  lib,
  unstablePkgs,
  ...
}:

{
  services.frigate = {
    enable = true;
    checkConfig = false; # Disable build-time check as it fails to resolve runtime env vars
    package = unstablePkgs.frigate;
    hostname = "homelab";

    settings = {
      mqtt = {
        enabled = true;
        host = "127.0.0.1";
        port = 1883;
      };

      detectors.ov = {
        type = "openvino";
        device = "CPU";
      };

      # Match the openvino ssdlite model's 300x300 input so the camera
      # processes and detector use the same shm buffer size.
      model = {
        width = 300;
        height = 300;
        input_tensor = "nhwc";
        input_pixel_format = "bgr";
        # The OpenVINO ssdlite model uses 1-based COCO class ids
        # (person = 1); without its own labelmap Frigate falls back to the
        # built-in 0-based labelmap.txt and every label is off by one.
        path = "${unstablePkgs.frigate.models.openvino.ssdlite_mobilenet_v2_coco.model}";
        labelmap_path = "${unstablePkgs.frigate.models.openvino.ssdlite_mobilenet_v2_coco.labelmap}";
      };

      face_recognition = {
        enabled = true;
        model_size = "small";
      };

      # Frigate's frontend checks this block to know go2rtc stream names
      # (MSE live view); the actual go2rtc service config is below.
      go2rtc.streams = {
        kitchen_cam = "rtsp://{FRIGATE_CAMERA_USER}:{FRIGATE_CAMERA_PASSWORD}@192.168.0.188:554/stream1";
        kitchen_cam_sub = "rtsp://{FRIGATE_CAMERA_USER}:{FRIGATE_CAMERA_PASSWORD}@192.168.0.188:554/stream2";
        living_room_cam = "rtsp://{FRIGATE_CAMERA_USER}:{FRIGATE_CAMERA_PASSWORD}@192.168.0.157:554/stream1";
        living_room_cam_sub = "rtsp://{FRIGATE_CAMERA_USER}:{FRIGATE_CAMERA_PASSWORD}@192.168.0.157:554/stream2";
        front_door_cam = "rtsp://{FRIGATE_CAMERA_USER}:{FRIGATE_CAMERA_PASSWORD}@192.168.0.121:554/stream1";
        front_door_cam_sub = "rtsp://{FRIGATE_CAMERA_USER}:{FRIGATE_CAMERA_PASSWORD}@192.168.0.121:554/stream2";
      };

      cameras = {
        kitchen_cam = {
          detect = {
            width = 640;
            height = 360;
          };
          ffmpeg.inputs = [
            {
              path = "rtsp://127.0.0.1:8554/kitchen_cam";
              input_args = "preset-rtsp-restream";
              roles = [ "record" ];
            }
            {
              path = "rtsp://127.0.0.1:8554/kitchen_cam_sub";
              input_args = "preset-rtsp-restream";
              roles = [ "detect" ];
            }
          ];
          live.streams = {
            main = "kitchen_cam";
            sub = "kitchen_cam_sub";
          };
          objects.track = [ "person" ]; # Focus on people to avoid car spam
        };
        living_room_cam = {
          detect = {
            width = 640;
            height = 360;
          };
          ffmpeg.inputs = [
            {
              path = "rtsp://127.0.0.1:8554/living_room_cam";
              input_args = "preset-rtsp-restream";
              roles = [ "record" ];
            }
            {
              path = "rtsp://127.0.0.1:8554/living_room_cam_sub";
              input_args = "preset-rtsp-restream";
              roles = [ "detect" ];
            }
          ];
          live.streams = {
            main = "living_room_cam";
            sub = "living_room_cam_sub";
          };
          objects.track = [ "person" ];
        };
        front_door_cam = {
          detect = {
            width = 640;
            height = 360;
          };
          ffmpeg.inputs = [
            {
              path = "rtsp://127.0.0.1:8554/front_door_cam";
              input_args = "preset-rtsp-restream";
              roles = [ "record" ];
            }
            {
              path = "rtsp://127.0.0.1:8554/front_door_cam_sub";
              input_args = "preset-rtsp-restream";
              roles = [ "detect" ];
            }
          ];
          live.streams = {
            main = "front_door_cam";
            sub = "front_door_cam_sub";
          };
          objects.track = [ "person" ];
        };
      };

      # Motion + event recording, no continuous footage.
      record = {
        enabled = true;
        continuous.days = 0;
        motion.days = 3;
        alerts = {
          pre_capture = 5;
          post_capture = 5;
          retain = {
            days = 30;
            mode = "all";
          };
        };
        detections = {
          pre_capture = 5;
          post_capture = 5;
          retain = {
            days = 30;
            mode = "all";
          };
        };
      };

      snapshots = {
        enabled = true;
        retain.default = 30;
      };
    };
  };

  # Load camera credentials from a secrets file
  systemd.services.frigate.serviceConfig.EnvironmentFile = "/etc/nixos/secrets/frigate.env";

  # The NixOS frigate module does not bundle go2rtc; it expects a separate
  # go2rtc.service on 127.0.0.1:1984 whose stream names match the cameras.
  services.go2rtc = {
    enable = true;
    settings = {
      api.listen = "127.0.0.1:1984";
      rtsp.listen = ":8554";
      webrtc.listen = ":8555";
      streams = {
        kitchen_cam = "rtsp://\${FRIGATE_CAMERA_USER}:\${FRIGATE_CAMERA_PASSWORD}@192.168.0.188:554/stream1";
        kitchen_cam_sub = "rtsp://\${FRIGATE_CAMERA_USER}:\${FRIGATE_CAMERA_PASSWORD}@192.168.0.188:554/stream2";
        living_room_cam = "rtsp://\${FRIGATE_CAMERA_USER}:\${FRIGATE_CAMERA_PASSWORD}@192.168.0.157:554/stream1";
        living_room_cam_sub = "rtsp://\${FRIGATE_CAMERA_USER}:\${FRIGATE_CAMERA_PASSWORD}@192.168.0.157:554/stream2";
        front_door_cam = "rtsp://\${FRIGATE_CAMERA_USER}:\${FRIGATE_CAMERA_PASSWORD}@192.168.0.121:554/stream1";
        front_door_cam_sub = "rtsp://\${FRIGATE_CAMERA_USER}:\${FRIGATE_CAMERA_PASSWORD}@192.168.0.121:554/stream2";
      };
    };
  };
  systemd.services.go2rtc.serviceConfig.EnvironmentFile = "/etc/nixos/secrets/frigate.env";

  # Ensure Frigate waits for the storage mount
  systemd.services.frigate.unitConfig.RequiresMountsFor = [
    "/storage"
    "/var/lib/frigate"
  ];

  # Use a bind mount instead of a symlink to move storage to the HDD.
  # This makes it appear as a real directory on the other drive for 'df' and 'du'.
  fileSystems."/var/lib/frigate" = {
    device = "/storage/services/frigate";
    fsType = "none";
    options = [ "bind" ];
  };

  # Force Nginx to listen on all interfaces for the Frigate Web UI
  # The NixOS module defaults to 127.0.0.1:5000 for internal use,
  # but we want it accessible externally.
  services.nginx.virtualHosts."homelab" = {
    listen = lib.mkForce [
      {
        addr = "0.0.0.0";
        port = 5000;
      }
      {
        addr = "0.0.0.0";
        port = 8971;
      }
    ];
  };

  # Open the default Frigate Web UI and streaming ports
  networking.firewall.allowedTCPPorts = [
    5000 # Web UI (Unauthenticated/Legacy)
    8971 # Web UI (Authenticated - Frigate v0.13+)
    8554 # RTSP
    8555 # WebRTC
  ];
  networking.firewall.allowedUDPPorts = [
    8555 # WebRTC
  ];

  # Frigate needs access to hardware for potential acceleration and storage
  users.users.frigate.extraGroups = [
    "video"
    "render"
  ];

  # Ensure the storage directory exists with correct permissions
  systemd.tmpfiles.rules = [
    "d /storage/services/frigate 0750 frigate frigate -"
  ];
}
