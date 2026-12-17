require 'csv'

module ResponseAssertions
  def assert_sign_in_required(message = nil)
    assert_redirected_to new_user_session_path,
                         message || "#{request.method} #{request.path} should send a signed-out visitor to the sign-in page " \
                                    'but responded with ' + response.status.to_s + '. Check that its controller has before_action :authenticate_user!.'
  end

  def assert_forbidden(message = nil)
    assert_response :forbidden,
                    message || "#{request.method} #{request.path} should be forbidden for this role but responded with " \
                               "#{response.status}. Check the Pundit policy and the authorize call in the controller."
  end

  # Parses a CSV download, checking the UTF-8 byte order mark that ApplicationController#send_csv adds for Excel.
  def parsed_csv_response
    assert_equal 'text/csv; charset=utf-8', response.media_type + '; charset=' + response.charset.to_s,
                 "#{request.path} should be sent as UTF-8 CSV"
    body = response.body.dup.force_encoding(Encoding::UTF_8)
    assert body.start_with?(ApplicationController::UTF8_BOM),
           "#{request.path} should start with a UTF-8 byte order mark so Excel reads accented names correctly (see send_csv)"
    CSV.parse(body.delete_prefix(ApplicationController::UTF8_BOM), headers: true)
  end
end
