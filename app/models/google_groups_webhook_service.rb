require 'google/apis/admin_directory_v1'
require 'googleauth'

class GoogleGroupsWebhookService
  Admin = Google::Apis::AdminDirectoryV1

  # Custom error classes for better error handling
  class AuthenticationError < StandardError; end
  class WebhookSetupError < StandardError; end
  class PermissionError < StandardError; end
  class APIError < StandardError; end

  def initialize(admin_email)
    @admin_email = admin_email
    @service = Admin::DirectoryService.new
    @service.authorization = authorize
  rescue => e
    raise AuthenticationError, "Failed to initialize Google Groups webhook service: #{e.message}"
  end

  def setup_webhook_notifications(group_email, webhook_url)
    validate_group_email(group_email)
    validate_webhook_url(webhook_url)
    
    begin
      # Create channel for webhook notifications
      channel = Admin::Channel.new(
        id: "webhook-#{SecureRandom.hex(8)}",
        type: 'web_hook',
        address: webhook_url
      )

      # Set up the notification
      response = @service.watch_groups(
        Admin::WatchGroupsRequest.new(
          event: 'add', # Watch for member additions
          resource: channel
        )
      )
      
      {
        resource_id: response.resource_id,
        expiration: Time.at(response.expiration.to_i / 1000),
        channel_id: channel.id
      }
      
    rescue Google::Apis::ClientError => e
      handle_google_api_error(e)
    rescue Google::Apis::ServerError => e
      raise APIError, "Google API server error: #{e.message}"
    rescue Google::Apis::AuthorizationError => e
      raise PermissionError, "Authorization failed: #{e.message}"
    rescue => e
      raise APIError, "Unexpected error: #{e.message}"
    end
  end

  def stop_webhook_notifications(channel_id, resource_id)
    begin
      stop_channel = Admin::Channel.new(
        id: channel_id,
        resource_id: resource_id
      )
      
      @service.stop_channel(stop_channel)
      true
      
    rescue Google::Apis::ClientError => e
      handle_google_api_error(e)
    rescue Google::Apis::ServerError => e
      raise APIError, "Google API server error: #{e.message}"
    rescue Google::Apis::AuthorizationError => e
      raise PermissionError, "Authorization failed: #{e.message}"
    rescue => e
      raise APIError, "Unexpected error: #{e.message}"
    end
  end

  private

  def authorize
    # Webhook setup requires write permissions
    scopes = [
      'https://www.googleapis.com/auth/admin.directory.group',
      'https://www.googleapis.com/auth/admin.directory.group.member'
    ]
    
    # Validate that credentials exist
    unless Rails.application.credentials.google&.service_account
      raise AuthenticationError, "Google service account credentials not found in Rails credentials"
    end
    
    service_account_creds = Rails.application.credentials.google.service_account
    
    # Create credentials object from the stored credentials
    authorizer = Google::Auth::ServiceAccountCredentials.make_creds(
      json_key_io: StringIO.new(service_account_creds.to_json),
      scope: scopes
    )
    
    # Set the user to impersonate (domain-wide delegation)
    authorizer.sub = @admin_email
    authorizer.fetch_access_token!
    authorizer
  rescue Google::Auth::Error => e
    raise AuthenticationError, "Google authentication failed: #{e.message}"
  rescue => e
    raise AuthenticationError, "Failed to authorize service account: #{e.message}"
  end

  def validate_group_email(email)
    unless email&.include?('@')
      raise ArgumentError, "Invalid group email format: #{email}"
    end
  end

  def validate_webhook_url(url)
    unless url&.start_with?('https://')
      raise ArgumentError, "Webhook URL must use HTTPS: #{url}"
    end
  end

  def handle_google_api_error(error)
    case error.status_code
    when 400
      raise ArgumentError, "Invalid request: #{error.message}"
    when 401
      raise PermissionError, "Unauthorized: #{error.message}"
    when 403
      if error.message.include?('not found')
        raise WebhookSetupError, "Google Group not found or access denied: #{error.message}"
      else
        raise PermissionError, "Access forbidden: #{error.message}"
      end
    when 404
      raise WebhookSetupError, "Google Group not found: #{error.message}"
    when 429
      raise APIError, "Rate limit exceeded: #{error.message}"
    when 500..599
      raise APIError, "Google API server error (#{error.status_code}): #{error.message}"
    else
      raise APIError, "Google API error (#{error.status_code}): #{error.message}"
    end
  end
end
