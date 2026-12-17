require 'test_helper'

class AccessControlTest < ActionDispatch::IntegrationTest

  EVERYONE = %i[viewer manager admin].freeze
  MANAGERS = %i[manager admin].freeze
  ADMINS   = %i[admin].freeze
  REPORT_READERS = Reports::Definition::DEFAULT_VISIBLE_ROLES.map(&:to_sym).freeze
  ROLES = [:signed_out, *EVERYONE].freeze

  UNPROTECTED_CONTROLLERS = %r{\A(devise/|rails/|health\z)}

  Rule = Struct.new(:verb, :controller, :action, :allowed, :url, :params, :format, keyword_init: true) do
    def key
      "#{verb.to_s.upcase} #{controller}##{action}"
    end

    def name
      details = [*url.values.grep(String), format].compact
      details.empty? ? key : "#{key} (#{details.join(', ')})"
    end
  end

  def self.rule(verb, controller, action, allowed, url: {}, params: {}, format: nil)
    Rule.new(verb: verb, controller: controller, action: action, allowed: allowed, url: url, params: params, format: format)
  end

  def self.crud_rules(controller, record, allowed, create:, update:, except: [])
    [
      rule(:get,    controller, 'index',   allowed),
      rule(:get,    controller, 'new',     allowed),
      rule(:post,   controller, 'create',  allowed, params: create),
      rule(:get,    controller, 'edit',    allowed, url: { id: record }),
      rule(:patch,  controller, 'update',  allowed, url: { id: record }, params: update),
      rule(:delete, controller, 'destroy', allowed, url: { id: record })
    ].reject { |r| except.include?(r.action) }
  end

  LOOKUP_LISTS = {
    'admin/address_types'       => [:address_type,       ->(_) { { address_type: { name: 'Work' } } }],
    'admin/email_types'         => [:email_type,         ->(_) { { email_type: { name: 'Work' } } }],
    'admin/phone_types'         => [:phone_type,         ->(_) { { phone_type: { name: 'Work' } } }],
    'admin/mailing_preferences' => [:mailing_preference, ->(_) { { mailing_preference: { name: 'Post only' } } }],
    'admin/states'              => [:state,              ->(_) { { state: { name: 'Zedland', abbreviation: 'ZZ' } } }]
  }.freeze

  RULES = [
    *crud_rules('people', :person, MANAGERS,
                create: ->(_) { { person: { first_name: 'Grace', last_name: 'Hopper' } } },
                update: ->(_) { { person: { first_name: 'Grace', last_name: 'Hopper' } } }, except: %w[index]),
    rule(:get, 'people', 'index',   EVERYONE),
    rule(:get, 'people', 'show',    EVERYONE, url: { id: :person }),
    rule(:get, 'people', 'qr_code', EVERYONE, url: { id: :person }),

    *crud_rules('memberships', :membership, MANAGERS,
                create: ->(r) { { membership: { membership_type_id: r[:membership_type].id, member_ids: [r[:person].id] } } },
                update: ->(r) { { membership: { membership_type_id: r[:membership_type].id, member_ids: [r[:person].id] } } },
                except: %w[index]),
    rule(:get,  'memberships', 'index', EVERYONE),
    rule(:get,  'memberships', 'show',  EVERYONE, url: { id: :membership }),
    rule(:post, 'memberships', 'renew', MANAGERS, url: { id: :membership }),

    rule(:get, 'reports', 'index', EVERYONE),
    *Reports::Definition::REPORTS.flat_map do |key, report|
      format = (report[:formats] & %i[html text]).empty? ? report[:formats].first.to_s : nil
      [
        rule(:get,  'reports', key.to_s, REPORT_READERS, format: format),
        rule(:post, 'reports', key.to_s, REPORT_READERS, format: format),
        rule(:get,  'reports', 'filters', REPORT_READERS, url: { report: key.to_s })
      ] + (report[:filters].include?(:members) ? [rule(:get, 'reports', 'filter_members', REPORT_READERS, url: { report: key.to_s })] : [])
    end,

    rule(:get,   'account_passwords', 'edit',   EVERYONE),
    rule(:patch, 'account_passwords', 'update', EVERYONE,
         params: ->(_) { { user: { current_password: Factories::DEFAULT_PASSWORD, password: 'another-passphrase', password_confirmation: 'another-passphrase' } } }),

    *LOOKUP_LISTS.flat_map do |controller, (record, params)|
      crud_rules(controller, record, ADMINS, create: params, update: params)
    end,
    *crud_rules('admin/tags', :tag, ADMINS,
                create: ->(_) { { tag: { name: 'volunteer' } } },
                update: ->(_) { { tag: { name: 'helper' } } }),
    *crud_rules('admin/membership_periods', :unused_period, MANAGERS,
                create: ->(_) { { membership_period: { effective_date: '2027-05-01', expiration_date: '2028-08-31' } } },
                update: ->(_) { { membership_period: { effective_date: '2019-05-01', expiration_date: '2020-08-31' } } }),
    *crud_rules('admin/membership_types', :unused_membership_type, MANAGERS,
                create: ->(_) { { membership_type: { name: 'Family', cost: 45 } } },
                update: ->(_) { { membership_type: { name: 'Couple', cost: 40 } } }),
    rule(:patch, 'admin/membership_types', 'restore', MANAGERS, url: { id: :deleted_membership_type }),
    rule(:get,   'admin/report_visibilities', 'edit',   MANAGERS),
    rule(:patch, 'admin/report_visibilities', 'update', MANAGERS),

    *crud_rules('admin/users', :pending_user, MANAGERS,
                create: ->(_) { { user: { email: 'invitee@example.com', role: 'viewer' } } },
                update: ->(r) { { user: { email: r[:pending_user].email } } },
                except: %w[destroy]),
    rule(:delete, 'admin/users', 'destroy',           ADMINS,   url: { id: :deactivated_user }),
    rule(:post,   'admin/users', 'resend_invitation', MANAGERS, url: { id: :pending_user }),
    rule(:patch,  'admin/users', 'deactivate',        MANAGERS, url: { id: :pending_user }),
    rule(:patch,  'admin/users', 'reactivate',        MANAGERS, url: { id: :deactivated_user }),
    rule(:get,    'admin/user_passwords', 'edit',     ADMINS,   url: { user_id: :pending_user }),
    rule(:patch,  'admin/user_passwords', 'update',   ADMINS,   url: { user_id: :pending_user },
                                                                params: ->(_) { { user: { password: 'set-by-an-admin-1' } } })
  ].freeze

  # The record each route's :id or :user_id stands for, so swept routes resolve to something real.
  SWEEP_IDS = {
    'people' => :person, 'memberships' => :membership,
    'admin/tags' => :tag, 'admin/membership_periods' => :unused_period,
    'admin/membership_types' => :unused_membership_type, 'admin/users' => :pending_user,
    'admin/user_passwords' => :pending_user,
    **LOOKUP_LISTS.transform_values(&:first)
  }.freeze

  def self.app_routes
    Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller]
      next if controller.nil? || route.verb.blank? || UNPROTECTED_CONTROLLERS.match?(controller)

      { verb: route.verb, controller: controller, action: route.defaults[:action], path: route.path.spec.to_s }
    end
  end

  RULES.each do |rule|
    ROLES.each do |role|
      test "#{role}: #{rule.name}" do
        records
        sign_in create_user(role: role.to_s) unless role == :signed_out
        path = url_for(controller: rule.controller, action: rule.action, format: rule.format, only_path: true,
                       **rule.url.transform_values { |value| value.is_a?(Symbol) ? records.fetch(value).id : value })
        params = rule.params.respond_to?(:call) ? rule.params.call(records) : rule.params

        process rule.verb, path, params: params

        if role == :signed_out
          rule.format ? assert_response(:unauthorized, "signed-out #{rule.verb.upcase} #{path} should be refused") : assert_sign_in_required
        elsif rule.allowed.include?(role)
          assert (200..399).cover?(response.status) && response.location.to_s !~ /sign_in/,
                 "#{role} should be allowed to #{rule.verb.upcase} #{path}, but got #{response.status} #{response.location}. " \
                 "Check #{rule.controller.camelize}Controller##{rule.action} and its policy."
        else
          assert_forbidden "#{role} should be forbidden from #{rule.verb.upcase} #{path}, but got #{response.status} #{response.location}. " \
                           "Check the policy behind #{rule.controller.camelize}Controller##{rule.action}."
        end
      end
    end
  end

  test 'every app route has a row in the access matrix' do
    covered = RULES.map(&:key).to_set
    missing = self.class.app_routes.map { |route| "#{route[:verb].sub('PUT', 'PATCH')} #{route[:controller]}##{route[:action]}" }
                                   .uniq.reject { |key| covered.include?(key) }

    assert_empty missing, 'These routes have no access rule in RULES in test/integration/access_control_test.rb. ' \
                          "Add one saying which roles may use them:\n#{missing.join("\n")}"
  end

  test 'every route except Devise and the health checks sends a signed-out visitor to sign in' do
    routes = self.class.app_routes
    assert_operator routes.size, :>, 50, 'The sweep found suspiciously few routes; check app_routes'

    failures = routes.filter_map do |route|
      path = route[:path].sub('(.:format)', '').gsub(/:(\w+)/) { route_param(route[:controller], Regexp.last_match(1)) }
      process route[:verb].downcase.to_sym, path
      next if response.redirect? && response.location == new_user_session_url

      "#{route[:verb]} #{path} (#{route[:controller]}##{route[:action]}) responded #{response.status} #{response.location}"
    end

    assert_empty failures, "These routes don't send signed-out visitors to sign in. Check before_action :authenticate_user!:\n#{failures.join("\n")}"
  end

  private

  def route_param(controller, name)
    return 'membership_cards' if name == 'report'

    key = SWEEP_IDS.fetch(controller) { flunk "Add #{controller} to SWEEP_IDS in test/integration/access_control_test.rb so its routes can be swept" }
    records.fetch(key).id.to_s
  end

  def records
    @records ||= begin
      periods = create_current_periods
      person = create_person
      {
        person: person,
        membership: create_membership(members: [person], periods: [periods[:previous]]),
        membership_type: default_membership_type,
        unused_membership_type: create_membership_type,
        deleted_membership_type: create_membership_type.tap(&:discard),
        unused_period: create_period('2020-05-01', '2021-08-31'),
        tag: create_tag,
        address_type: create_address_type,
        email_type: create_email_type,
        phone_type: create_phone_type,
        mailing_preference: create_mailing_preference,
        state: create_state,
        pending_user: create_user(role: 'viewer', invitation_pending: true),
        deactivated_user: create_user(role: 'viewer', deactivated_at: 1.day.ago)
      }
    end
  end
end
