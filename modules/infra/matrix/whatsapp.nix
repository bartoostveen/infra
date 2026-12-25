{
  config,
  lib,
  flakeRoot,
  ...
}:

let
  port = 29329;

  inherit (lib) mkIf;

  cfg = config.infra.matrix;
in
{
  imports = [
    ../mautrix-whatsapp-go.nix
  ];

  config = mkIf (cfg.enable && cfg.whatsapp.enable) {
    services.mautrix-whatsapp-go = {
      enable = true;
      environmentFile = config.sops.secrets.mautrix-whatsapp-env.path;
      setupPostgres = true;
      settings = {
        appservice = {
          address = "http://localhost:${toString port}";
          async_transactions = false;
          bot = {
            avatar = "mxc://maunium.net/NeXNQarUbrlYBiPCpprYsRqr";
            displayname = "WhatsApp bridge bot";
            username = "whatsappbot";
          };
          ephemeral_events = true;
          hostname = "127.0.0.1";
          id = "whatsapp";
          inherit port;
          # public_address = "https://bridge.example.com";
          username_template = "whatsapp_{{.}}";
        };
        backfill = {
          enabled = true;
          max_catchup_messages = 500;
          max_initial_messages = 50;
          queue = {
            batch_delay = 20;
            batch_size = 100;
            enabled = false;
            max_batches = -1;
            max_batches_override = { };
          };
          threads.max_initial_messages = 50;
          unread_hours_threshold = 720;
        };
        bridge = {
          async_events = false;
          bridge_matrix_leave = false;
          bridge_notices = false;
          bridge_status_notices = "errors";
          cleanup_on_logout.enabled = false;
          command_prefix = "!whatsapp";
          cross_room_replies = false;
          deduplicate_matrix_messages = false;
          enable_send_state_requests = false;
          kick_matrix_users = true;
          mute_only_on_create = true;
          no_bridge_info_state_key = false;
          only_bridge_tags = [
            "m.favourite"
            "m.lowpriority"
          ];
          permissions = {
            "*" = "relay";
            "@bart:bartoostveen.nl" = "admin";
            "bartoostveen.nl" = "user";
          };
          personal_filtering_spaces = true;
          portal_create_filter = {
            always_deny_from_login = [ ];
            list = [ ];
            mode = "deny";
          };
          private_chat_portal_meta = true;
          relay.enabled = false;
          resend_bridge_info = false;
          revert_failed_state_changes = false;
          split_portals = false;
          tag_only_on_create = true;
          unknown_error_max_auto_reconnects = 10;
        };
        direct_media.enabled = false;
        encryption.allow = false;
        env_config_prefix = "MAUTRIX_WHATSAPP_";
        homeserver = {
          address = "https://${config.infra.matrix.domain}:443";
          async_media = false;
          domain = config.infra.matrix.fqdn;
          ping_interval_seconds = 0;
          software = "standard";
          websocket = false;
        };
        logging = {
          min_level = "debug";
          writers = [
            {
              format = "pretty-colored";
              type = "stdout";
            }
          ];
        };
        matrix = {
          delivery_receipts = true;
          federate_rooms = false;
          ghost_extra_profile_info = false;
          message_error_notices = true;
          message_status_events = false;
          sync_direct_chat_list = true;
          upload_file_threshold = 5242880;
        };
        network = {
          animated_sticker = {
            args = {
              fps = 25;
              height = 320;
              width = 320;
            };
            target = "webp";
          };
          archive_tag = null;
          browser_name = "unknown";
          call_start_notices = true;
          direct_media_auto_request = true;
          disable_status_broadcast_send = true;
          disable_view_once = false;
          displayname_template = "{{or .FullName .BusinessName .PushName .Phone .RedactedPhone \"Unknown user\"}} (WA)";
          enable_status_broadcast = true;
          extev_polls = false;
          force_active_delivery_receipts = false;
          get_proxy_url = null;
          history_sync = {
            backwards_on_demand = false;
            dispatch_wait = "1m";
            full_sync_config = {
              days_limit = null;
              size_mb_limit = null;
              storage_quota_mb = null;
            };
            max_initial_conversations = -1;
            media_requests = {
              auto_request_media = true;
              max_async_handle = 2;
              request_local_time = 120;
              request_method = "immediate";
            };
            request_full_sync = false;
          };
          identity_change_notices = false;
          initial_auto_reconnect = true;
          lazy_avatars = false;
          max_member_sync = -1;
          mute_status_broadcast = true;
          os_name = "Mautrix-WhatsApp bridge";
          pinned_tag = "m.favourite";
          proxy = null;
          proxy_only_login = false;
          send_presence_on_typing = false;
          status_broadcast_tag = "m.lowpriority";
          url_previews = false;
          use_whatsapp_retry_store = false;
          whatsapp_thumbnail = false;
        };
        provisioning.shared_secret = "disable";
        public_media.enabled = false;
      };
    };

    systemd.services.mautrix-whatsapp.wants = [ "continuwuity.service" ];
    systemd.services.mautrix-whatsapp.after = [ "continuwuity.service" ];

    infra.backup.jobs.state.paths = [ config.services.mautrix-whatsapp-go.dataDir ];

    sops.secrets.mautrix-whatsapp-env = {
      format = "binary";
      owner = "mautrix-whatsapp";
      group = "mautrix-whatsapp";
      sopsFile = /${flakeRoot}/secrets/mautrix/mautrix-whatsapp.env.sentinel.secret;
      mode = "0600";
      restartUnits = [ "mautrix-whatsapp.service" ];
    };
  };
}
