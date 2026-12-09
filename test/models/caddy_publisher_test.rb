require "test_helper"

class CaddyPublisherTest < ActiveSupport::TestCase
  BASE_CADDYFILE = <<~CADDYFILE
    {
        admin localhost:2019
        email admin@example.com
        servers {
            timeouts {
                write_idle -1s
            }
        }
    }

    (cloudflare_tls) {
        tls {
            dns cloudflare test-token
        }
    }

    # Alpha
    alpha.example.com {
        import cloudflare_tls
        reverse_proxy 192.0.2.10:8080 {
            stream_close_delay 5m
        }
    }

    # Beta
    beta.example.com {
        import cloudflare_tls
        reverse_proxy localhost:3004 {
            stream_close_delay 5m
        }
    }
  CADDYFILE

  setup do
    @setting = Setting.instance
    @setting.update!(acme_email: "admin@example.com", cloudflare_token: "test-token")
    Service.create!(name: "Alpha", hostname: "alpha.example.com", upstream_host: "192.0.2.10", upstream_port: 8080)
    Service.create!(name: "Beta", hostname: "beta.example.com", upstream_host: "localhost", upstream_port: 3004)
    Service.create!(name: "Off", hostname: "off.example.com", upstream_host: "localhost", upstream_port: 9, enabled: false)
  end

  test "render is unchanged when no client networks are blocked" do
    assert_equal BASE_CADDYFILE, CaddyPublisher.render
  end

  test "render ignores a blocked list that is only whitespace" do
    @setting.update!(blocked_client_networks: " \n\r\n  \n")

    assert_equal BASE_CADDYFILE, CaddyPublisher.render
  end

  test "render aborts requests from blocked client networks on every site" do
    @setting.update!(blocked_client_networks: "192.0.2.0/24\n2001:db8::/32\n192.0.2.7\n")

    expected = <<~CADDYFILE
      {
          admin localhost:2019
          email admin@example.com
          servers {
              timeouts {
                  write_idle -1s
              }
          }
      }

      (cloudflare_tls) {
          tls {
              dns cloudflare test-token
          }
      }

      (blocked_clients) {
          @blocked remote_ip 192.0.2.0/24 2001:db8::/32 192.0.2.7/32
          abort @blocked
      }

      # Alpha
      alpha.example.com {
          import cloudflare_tls
          import blocked_clients
          reverse_proxy 192.0.2.10:8080 {
              stream_close_delay 5m
          }
      }

      # Beta
      beta.example.com {
          import cloudflare_tls
          import blocked_clients
          reverse_proxy localhost:3004 {
              stream_close_delay 5m
          }
      }
    CADDYFILE

    caddyfile = CaddyPublisher.render

    assert_equal expected, caddyfile
    assert_equal Service.enabled.count, caddyfile.scan(/^    import blocked_clients\n    reverse_proxy /).size
  end

  test "render never passes an unparseable network through to Caddy" do
    # Bypasses validation, as a hand-edited database would.
    @setting.update_column(:blocked_client_networks, "192.0.2.0/24\nnot-a-network\n2001:db8::1%eth0\n192.0.2.0/24 }")

    caddyfile = CaddyPublisher.render

    assert_equal [ "    @blocked remote_ip 192.0.2.0/24\n" ], caddyfile.lines.grep(/remote_ip/)
    assert_equal BASE_CADDYFILE.scan("reverse_proxy").size, caddyfile.scan("import blocked_clients").size
  end

  test "render leaves the Caddyfile unchanged when no blocked network parses" do
    @setting.update_column(:blocked_client_networks, "example.com\n192.0.2.300")

    assert_equal BASE_CADDYFILE, CaddyPublisher.render
  end
end
