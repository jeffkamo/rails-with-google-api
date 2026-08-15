class WebhooksController < ApplicationController
  # Skip CSRF protection for webhooks (they use their own authentication)
  skip_before_action :verify_authenticity_token

  before_action :verify_google_signature, only: [:google_groups]
  
  # Google Groups webhook endpoint
  def google_groups
    begin
      # Log the webhook event data (excluding sensitive information)
      log_webhook_event(request)
      
      # Process the webhook payload
      process_google_groups_event(webhook_payload)
      
      # Return success response
      render json: { status: 'success', message: 'Webhook processed successfully' }, status: :ok
      
    rescue => e
      Rails.logger.error "Webhook processing error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      
      render json: { status: 'error', message: 'Webhook processing failed' }, status: :internal_server_error
    end
  end
  
  private
  
  def verify_google_signature
    # Get the signature from the Authorization header
    auth_header = request.headers['Authorization']
    
    unless auth_header&.start_with?('Bearer ')
      Rails.logger.warn "Missing or invalid Authorization header"
      render json: { error: 'Unauthorized' }, status: :unauthorized
      return
    end
    
    # Extract the JWT token
    jwt_token = auth_header.split(' ').last
    
    begin
      # Verify the JWT token
      decoded_token = verify_google_jwt(jwt_token)
      
      # Store the verified payload for use in the action
      @verified_payload = decoded_token
      
    rescue JWT::DecodeError => e
      Rails.logger.warn "JWT decode error: #{e.message}"
      render json: { error: 'Invalid token' }, status: :unauthorized
    rescue JWT::VerificationError => e
      Rails.logger.warn "JWT verification error: #{e.message}"
      render json: { error: 'Token verification failed' }, status: :unauthorized
    rescue => e
      Rails.logger.error "Unexpected JWT error: #{e.message}"
      render json: { error: 'Authentication failed' }, status: :unauthorized
    end
  end
  
  def verify_google_jwt(token)
    # Get Google's public keys for JWT verification
    jwks_uri = 'https://www.googleapis.com/oauth2/v3/certs'
    
    # Fetch Google's public keys (with caching)
    jwks = fetch_google_jwks(jwks_uri)
    
    # Decode and verify the JWT
    JWT.decode(
      token,
      nil, # We'll verify with the public key from JWKS
      true, # Verify signature
      {
        algorithm: 'RS256',
        iss: 'https://accounts.google.com', # Google's issuer
        verify_iss: true,
        aud: Rails.application.credentials.google&.webhook&.audience, # Your webhook audience
        verify_aud: true,
        jwks: jwks
      }
    )
  end
  
  def fetch_google_jwks(jwks_uri)
    # Cache JWKS for 1 hour to avoid fetching on every request
    Rails.cache.fetch('google_jwks', expires_in: 1.hour) do
      response = Net::HTTP.get_response(URI(jwks_uri))
      
      unless response.is_a?(Net::HTTPSuccess)
        raise "Failed to fetch Google JWKS: #{response.code} #{response.message}"
      end
      
      JSON.parse(response.body)
    end
  end
  
  def webhook_payload
    @webhook_payload ||= JSON.parse(request.body.read)
  rescue JSON::ParserError => e
    Rails.logger.error "Invalid JSON payload: #{e.message}"
    raise "Invalid JSON payload"
  end
  
  def log_webhook_event(request)
    # Create a sanitized version of the request for logging
    sanitized_request = {
      method: request.method,
      path: request.path,
      query_params: request.query_parameters,
      content_type: request.content_type,
      user_agent: request.user_agent,
      remote_ip: request.remote_ip,
      timestamp: Time.current.iso8601,
      payload: webhook_payload,
      # Note: We intentionally exclude:
      # - Authorization header
      # - Cookies
      # - Other sensitive headers
    }
    
    Rails.logger.info "Google Groups Webhook Event: #{sanitized_request.to_json}"
  end
  
  def process_google_groups_event(payload)
    # Extract event information from the webhook payload
    event_type = payload.dig('eventType')
    group_id = payload.dig('groupId')
    member_email = payload.dig('member', 'email')
    member_role = payload.dig('member', 'role')
    
    Rails.logger.info "Processing Google Groups event: #{event_type} for group #{group_id}"
    
    case event_type
    when 'member_added'
      Rails.logger.info "Member added: #{member_email} with role #{member_role} to group #{group_id}"
      # Add your custom logic here for when a member is added
      
    when 'member_removed'
      Rails.logger.info "Member removed: #{member_email} from group #{group_id}"
      # Add your custom logic here for when a member is removed
      
    when 'member_role_changed'
      Rails.logger.info "Member role changed: #{member_email} to role #{member_role} in group #{group_id}"
      # Add your custom logic here for when a member's role changes
      
    else
      Rails.logger.info "Unknown event type: #{event_type}"
    end
    
    # You can add more sophisticated event processing here
    # For example, updating a local database, sending notifications, etc.
  end
end
