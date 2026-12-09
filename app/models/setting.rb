require "ipaddr"

class Setting < ApplicationRecord
  has_secure_password :admin_password, validations: false

  # Singleton — there is only ever one row. Use Setting.instance to access it.
  validates :acme_email, presence: true,
                         format: { with: URI::MailTo::EMAIL_REGEXP },
                         if: :configured?
  validates :cloudflare_token, presence: true, if: :configured?
  validates :admin_password, length: { minimum: 12 }, allow_nil: true
  validate :blocked_client_networks_are_ip_ranges

  def self.instance
    first_or_create!
  end

  def configured?
    acme_email.present? || cloudflare_token.present?
  end

  def complete?
    acme_email.present? && cloudflare_token.present?
  end

  def admin_password_configured?
    admin_password_digest.present?
  end

  def change_admin_password!(password)
    update!(admin_password: password)
  end

  # Preset lists for the service form. One entry per line; the first line is the
  # preselected default. Used as datalist suggestions, merged with values
  # derived from existing services.
  def upstream_host_list = list_from(upstream_hosts)
  def base_domain_list   = list_from(base_domains)

  # Client networks Caddy refuses to serve: one IPv4/IPv6 address or CIDR per
  # line, as typed.
  def blocked_client_network_list = list_from(blocked_client_networks)

  # The same networks in the canonical "address/prefix" form that Caddy's
  # remote_ip matcher parses (e.g. "2001:db8::1" => "2001:db8::1/128",
  # "192.0.2.0/255.255.255.0" => "192.0.2.0/24"). Entries that don't parse are
  # dropped rather than passed through: Caddy rejects the whole config on a
  # single bad range, which would stop every site. Validation keeps such
  # entries from being saved in the first place.
  def blocked_client_cidrs
    blocked_client_network_list.filter_map { |entry| cidr_for(entry) }.uniq
  end

  private

  def list_from(text)
    text.to_s.split("\n").map(&:strip).reject(&:empty?).uniq
  end

  def blocked_client_networks_are_ip_ranges
    blocked_client_network_list.each do |entry|
      next if cidr_for(entry)

      errors.add(:blocked_client_networks, "contains #{entry.inspect}, which is not an IPv4/IPv6 address or CIDR range")
    end
  end

  # IPAddr is laxer than Caddy's parser in a few ways (brackets, netmask
  # notation, zone IDs). Re-serialising from the parsed value covers the first
  # two; IPv6 zone IDs have no meaning for a remote_ip range, so reject them.
  def cidr_for(entry)
    ip = IPAddr.new(entry)
    return if ip.ipv6? && ip.zone_id

    "#{ip}/#{ip.prefix}"
  rescue IPAddr::Error
    nil
  end
end
