require "test_helper"

class SettingTest < ActiveSupport::TestCase
  test "change_admin_password stores a bcrypt digest" do
    setting = Setting.instance

    setting.change_admin_password!("a new secure password")

    assert setting.reload.admin_password_configured?
    assert setting.authenticate_admin_password("a new secure password")
    assert_not_equal "a new secure password", setting.admin_password_digest
  end

  test "admin password must be at least twelve characters" do
    setting = Setting.instance

    assert_not setting.update(admin_password: "too short")
    assert_includes setting.errors[:admin_password], "is too short (minimum is 12 characters)"
  end

  test "blocked client networks default to empty" do
    setting = Setting.instance

    assert setting.valid?
    assert_equal [], setting.blocked_client_network_list
    assert_equal [], setting.blocked_client_cidrs
  end

  test "blocked client networks accept IPv4 and IPv6 addresses and CIDR ranges" do
    setting = Setting.instance

    assert setting.update(blocked_client_networks: "192.0.2.1\n  192.0.2.0/24  \n\n2001:db8::1\r\n2001:db8::/32\n")
    assert_equal [ "192.0.2.1", "192.0.2.0/24", "2001:db8::1", "2001:db8::/32" ],
                 setting.reload.blocked_client_network_list
    assert_equal [ "192.0.2.1/32", "192.0.2.0/24", "2001:db8::1/128", "2001:db8::/32" ],
                 setting.blocked_client_cidrs
  end

  test "blocked client CIDRs are normalised to the form Caddy parses" do
    setting = Setting.instance

    assert setting.update(blocked_client_networks: "[2001:db8::1]\n192.0.2.0/255.255.255.0\n192.0.2.77/24\n2001:DB8:0:0::/48")
    assert_equal [ "2001:db8::1/128", "192.0.2.0/24", "2001:db8::/48" ], setting.blocked_client_cidrs
  end

  test "blocked client networks reject entries that are not an IP address or CIDR range" do
    [
      "example.com",
      "192.0.2.256",
      "192.0.2",
      "192.0.2.0/33",
      "192.0.2.0/",
      "192.0.2.0/024",
      "2001:db8::/129",
      "2001:db8::g",
      "2001:db8::1%eth0",
      "192.0.2.0/24 2001:db8::/32",
      "192.0.2.0/24}",
      "{remote_host}",
      "# office"
    ].each do |bad|
      setting = Setting.instance
      setting.blocked_client_networks = "192.0.2.0/24\n#{bad}\n2001:db8::/32"

      assert_not setting.valid?, "expected #{bad.inspect} to be rejected"
      assert_equal [ "contains #{bad.inspect}, which is not an IPv4/IPv6 address or CIDR range" ],
                   setting.errors[:blocked_client_networks]
    end
  end

  test "an invalid blocked client network is not saved" do
    setting = Setting.instance

    assert_not setting.update(blocked_client_networks: "192.0.2.0/24\nnot-a-network")
    assert_equal "", setting.reload.blocked_client_networks
  end
end
