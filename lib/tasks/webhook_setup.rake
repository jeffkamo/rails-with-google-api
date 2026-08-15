require 'google/apis/admin_directory_v1'
require 'googleauth'

namespace :webhook do
  desc "Check current domain-wide delegation scopes"
  task :check_scopes do
    puts "Checking domain-wide delegation scopes..."
    
    # Check if service account is configured
    unless Rails.application.credentials.google&.service_account
      puts "❌ Google service account not configured"
      exit 1
    end
    
    service_account_creds = Rails.application.credentials.google.service_account
    client_id = service_account_creds['client_id']
    
    puts "✅ Service account configured"
    puts "Client ID: #{client_id}"
    
    puts "\n📋 Required scopes for webhook setup:"
    puts "✅ https://www.googleapis.com/auth/admin.directory.group"
    puts "✅ https://www.googleapis.com/auth/admin.directory.group.member"
    
    puts "\n🔧 To update your scopes:"
    puts "1. Go to https://admin.google.com/"
    puts "2. Navigate to Security → API Controls → Domain-wide Delegation"
    puts "3. Find your service account (Client ID: #{client_id})"
    puts "4. Click 'Edit' and add the required scopes above"
    puts "5. Save the changes"
    
    puts "\n⚠️  Note: Your existing GoogleGroupsService uses read-only scopes"
    puts "   The new GoogleGroupsWebhookService uses write scopes for webhook setup"
  end

  desc "Set up Google Groups webhook notifications"
  task setup: :environment do
    puts "Setting up Google Groups webhook notifications..."
    
    # Check if credentials are configured
    unless Rails.application.credentials.google&.webhook&.audience
      puts "❌ Webhook audience not configured in Rails credentials"
      puts "Please add the following to your credentials:"
      puts "google:"
      puts "  webhook:"
      puts "    audience: 'your-webhook-audience-identifier'"
      exit 1
    end
    
    puts "✅ Webhook audience configured: #{Rails.application.credentials.google.webhook.audience}"
    
    # Check if service account is configured
    unless Rails.application.credentials.google&.service_account
      puts "❌ Google service account not configured"
      exit 1
    end
    
    puts "✅ Google service account configured"
    
    # Test webhook endpoint
    puts "\n🔗 Your webhook endpoint is available at:"
    puts "POST #{Rails.application.routes.url_helpers.webhooks_google_groups_url(host: 'yourdomain.com')}"
    
    puts "\n📋 Next steps:"
    puts "1. Configure Google Workspace push notifications"
    puts "2. Set up your webhook URL in Google Admin Console"
    puts "3. Test the webhook with a sample request"
    puts "4. Monitor your Rails logs for webhook events"
    
    puts "\n📖 See WEBHOOK_SETUP.md for detailed configuration instructions"
  end
  
  desc "Test webhook endpoint (requires valid JWT token)"
  task :test, [:jwt_token] => :environment do |t, args|
    if args[:jwt_token].blank?
      puts "❌ Please provide a JWT token:"
      puts "rake webhook:test[YOUR_JWT_TOKEN]"
      exit 1
    end
    
    puts "Testing webhook endpoint..."
    
    # Test the webhook endpoint
    require 'net/http'
    require 'uri'
    require 'json'
    
    uri = URI("#{Rails.application.routes.url_helpers.webhooks_google_groups_url(host: 'localhost:3000')}")
    
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = false # Change to true for production
    
    request = Net::HTTP::Post.new(uri)
    request['Content-Type'] = 'application/json'
    request['Authorization'] = "Bearer #{args[:jwt_token]}"
    
    # Sample webhook payload
    sample_payload = {
      eventType: 'member_added',
      groupId: 'test-group@yourdomain.com',
      member: {
        email: 'test-member@yourdomain.com',
        role: 'MEMBER'
      }
    }
    
    request.body = sample_payload.to_json
    
    begin
      response = http.request(request)
      puts "Response Code: #{response.code}"
      puts "Response Body: #{response.body}"
      
      if response.code == '200'
        puts "✅ Webhook test successful!"
      else
        puts "❌ Webhook test failed"
      end
    rescue => e
      puts "❌ Error testing webhook: #{e.message}"
    end
  end
  
  desc "Generate sample webhook payload for testing"
  task sample_payload: :environment do
    sample_payloads = {
      member_added: {
        eventType: 'member_added',
        groupId: 'your-group@yourdomain.com',
        member: {
          email: 'newmember@yourdomain.com',
          role: 'MEMBER'
        },
        timestamp: Time.current.iso8601
      },
      member_removed: {
        eventType: 'member_removed',
        groupId: 'your-group@yourdomain.com',
        member: {
          email: 'removedmember@yourdomain.com',
          role: 'MEMBER'
        },
        timestamp: Time.current.iso8601
      },
      member_role_changed: {
        eventType: 'member_role_changed',
        groupId: 'your-group@yourdomain.com',
        member: {
          email: 'member@yourdomain.com',
          role: 'MANAGER'
        },
        previous_role: 'MEMBER',
        timestamp: Time.current.iso8601
      }
    }
    
    puts "Sample webhook payloads:"
    puts "=" * 50
    
    sample_payloads.each do |event_type, payload|
      puts "\n#{event_type.to_s.upcase}:"
      puts JSON.pretty_generate(payload)
      puts "-" * 30
    end
  end

  desc "Use Google SDK to setup webhook notifications"
  task :setup_push_notifications do
    puts "Setting up push notifications..."

    # Check if service account is configured
    unless Rails.application.credentials.google&.service_account
      puts "❌ Google service account not configured"
      exit 1
    end

    puts "✅ Google service account credentials configured"

    # Check if webhook configuration is available
    unless Rails.application.credentials.google&.webhook&.group_email
      puts "❌ Webhook group_email not configured in Rails credentials"
      puts "Please add the following to your credentials:"
      puts "google:"
      puts "  webhook:"
      puts "    group_email: 'your-group@yourdomain.com'"
      exit 1
    end

    unless Rails.application.credentials.google&.webhook&.url
      puts "❌ Webhook URL not configured in Rails credentials"
      puts "Please add the following to your credentials:"
      puts "google:"
      puts "  webhook:"
      puts "    url: 'https://yourdomain.com/webhooks/google_groups'"
      exit 1
    end

    # Initialize the webhook service
    begin
      admin_email = Rails.application.credentials.google.webhook.admin_email || 'admin@yourdomain.com'
      webhook_service = GoogleGroupsWebhookService.new(admin_email)
      
      puts "✅ Webhook service initialized with admin email: #{admin_email}"
      
    rescue => e
      puts "❌ Error initializing webhook service: #{e.message}"
      puts "\n💡 Make sure you have the correct scopes configured:"
      puts "   - https://www.googleapis.com/auth/admin.directory.group"
      puts "   - https://www.googleapis.com/auth/admin.directory.group.member"
      exit 1
    end

    # Set up push notification for a specific group
    group_email = Rails.application.credentials.google.webhook.group_email
    webhook_url = Rails.application.credentials.google.webhook.url

    # Set up the notification
    begin
      puts "Setting up webhook for group: #{group_email}"
      puts "Webhook URL: #{webhook_url}"
      
      result = webhook_service.setup_webhook_notifications(group_email, webhook_url)
      
      puts "✅ Webhook configured successfully!"
      puts "Resource ID: #{result[:resource_id]}"
      puts "Expiration: #{result[:expiration]}"
      puts "Channel ID: #{result[:channel_id]}"
      
      puts "\n📝 Save these values for future reference:"
      puts "Channel ID: #{result[:channel_id]}"
      puts "Resource ID: #{result[:resource_id]}"
      
    rescue GoogleGroupsWebhookService::PermissionError => e
      puts "❌ Permission denied: #{e.message}"
      puts "\n💡 You need to update your domain-wide delegation scopes:"
      puts "1. Go to https://admin.google.com/"
      puts "2. Navigate to Security → API Controls → Domain-wide Delegation"
      puts "3. Edit your service account and add these scopes:"
      puts "   - https://www.googleapis.com/auth/admin.directory.group"
      puts "   - https://www.googleapis.com/auth/admin.directory.group.member"
      
    rescue GoogleGroupsWebhookService::WebhookSetupError => e
      puts "❌ Webhook setup failed: #{e.message}"
      
    rescue => e
      puts "❌ Error setting up webhook: #{e.message}"
    end
  end
end
