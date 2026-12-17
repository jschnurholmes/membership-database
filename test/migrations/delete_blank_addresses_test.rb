require 'test_helper'
require Rails.root.join('db/migrate/20261217000000_delete_blank_addresses')

class DeleteBlankAddressesTest < ActiveSupport::TestCase
  def blank_address(membership, **columns)
    address = create_address(membership)
    address.update_columns({ line_1: nil, line_2: nil, city: nil, zip_code: nil }.merge(columns))
    address
  end

  test 'up deletes addresses whose line_1, line_2, city, and zip_code are all blank and leaves the rest untouched' do
    membership = create_membership
    null_blank = blank_address(membership)
    empty_blank = blank_address(membership, line_1: '', line_2: '', city: '', zip_code: '')
    whitespace_blank = blank_address(membership, line_1: '  ', line_2: "\t", city: "\n", zip_code: ' ')
    discarded_blank = blank_address(membership, discarded_at: Time.current)
    city_only = blank_address(membership, city: 'Brooklyn')
    line_2_only = blank_address(membership, line_2: 'Apt 4')
    full = create_address(membership)
    discarded_full = create_address(membership, discarded_at: Time.current)
    kept = [city_only, line_2_only, full, discarded_full]
    before = Address.unscoped.where(id: kept.map(&:id)).order(:id).map(&:attributes)

    DeleteBlankAddresses.new.up

    gone = [null_blank, empty_blank, whitespace_blank, discarded_blank]
    assert_empty Address.unscoped.where(id: gone.map(&:id)), 'addresses with every text column blank should have been deleted, including soft-deleted ones (db/migrate/20261217000000_delete_blank_addresses.rb)'
    assert_equal before, Address.unscoped.where(id: kept.map(&:id)).order(:id).map(&:attributes), 'addresses with any filled text column should be untouched'
  end

  test 'down is irreversible' do
    assert_raises(ActiveRecord::IrreversibleMigration) { DeleteBlankAddresses.new.down }
  end
end
