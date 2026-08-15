# Google Groups Webhook Setup Guide

This guide will walk you through setting up a secure webhook to receive Google Groups notifications.

## Overview

The webhook implementation includes:
- **JWT-based authentication** to verify requests come from Google
- **Secure logging** that excludes sensitive headers and credentials
- **Event processing** for Google Groups member changes
- **Error handling** with proper HTTP status codes

## Prerequisites

- ✅ Google Workspace domain with admin privileges
- ✅ Rails application with Google Groups integration (already set up)
- ✅ Publicly accessible webhook URL (for Google to send requests to)

## Step 1: Install Required Gems

The following gems have been added to your `Gemfile`:

```ruby
# JWT handling for webhook authentication
gem "jwt"
gem "net-http"
```

Run bundle install:

```bash
bundle install
```

## Step 2: Configure Rails Credentials

You need to add webhook configuration to your Rails encrypted credentials. The webhook expects a specific audience value that Google will use to sign the JWT tokens.

### Add Webhook Credentials

```bash
bin/rails credentials:edit
```

Add the following structure to your credentials:

```yaml
google:
  service_account:
    # ... your existing service account credentials ...
  
  webhook:
    audience: "your-webhook-audience-identifier"
    # This should be a unique identifier for your webhook
    # Example: "https://yourdomain.com/webhooks/google_groups"
    # or just: "your-app-name-webhook"
```

**Important**: The `audience` value must match what you configure in Google Workspace.

## Step 3: Google Workspace Configuration

### 3.1 Enable Google Groups API Notifications

1. Go to [Google Admin Console](https://admin.google.com/)
2. Navigate to **Security** → **API Controls** → **Domain-wide Delegation**
3. Find your existing service account (the one you created for Google Groups API)
4. Click **Edit** and add the following OAuth scopes:
   ```
   https://www.googleapis.com/auth/admin.directory.group
   https://www.googleapis.com/auth/admin.directory.group.member
   ```

   **Important**: Webhook setup requires **write permissions**, not just read-only access!

   **Scope Comparison**:
   - ❌ `https://www.googleapis.com/auth/admin.directory.group.readonly` (read-only, insufficient for webhooks)
   - ✅ `https://www.googleapis.com/auth/admin.directory.group` (write access, required for webhooks)
   - ✅ `https://www.googleapis.com/auth/admin.directory.group.member` (member management, recommended)

### 3.2 Configure Webhook Notifications

1. In Google Admin Console, go to **Security** → **API Controls** → **Domain-wide Delegation**
2. Create a new API client or use your existing one
3. Add the webhook scope:
   ```
   https://www.googleapis.com/auth/admin.directory.group
   ```
4. Note the **Client ID** - you'll need this for the webhook configuration

### 3.3 Set Up Push Notifications

You'll need to configure push notifications for Google Groups. This is typically done through the Google Admin SDK API or Google Cloud Console.

#### Option A: Using Google Cloud Console

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Select your project
3. Navigate to **APIs & Services** → **Credentials**
4. Find your service account
5. Go to **APIs & Services** → **Library**
6. Enable **Google Groups Settings API** if not already enabled

#### Option B: Using Google Cloud Pub/Sub (Recommended)

Google Groups webhooks are typically set up using Google Cloud Pub/Sub. Here's how to configure it:

1. **Enable Pub/Sub API**:
   - Go to [Google Cloud Console](https://console.cloud.google.com/)
   - Navigate to **APIs & Services** → **Library**
   - Search for "Cloud Pub/Sub API" and enable it

2. **Create a Pub/Sub Topic**:
   ```bash
   # Using gcloud CLI
   gcloud pubsub topics create google-groups-webhook
   ```

3. **Create a Pub/Sub Subscription**:
   ```bash
   # Create subscription that pushes to your webhook
   gcloud pubsub subscriptions create google-groups-subscription \
     --topic=google-groups-webhook \
     --push-endpoint=https://yourdomain.com/webhooks/google_groups
   ```

4. **Configure Domain-wide Delegation**:
   - In Google Admin Console, go to **Security** → **API Controls** → **Domain-wide Delegation**
   - Add your service account with the scope: `https://www.googleapis.com/auth/admin.directory.group`

#### Option C: Manual Configuration in Google Admin Console

1. Go to [Google Admin Console](https://admin.google.com/)
2. Navigate to **Security** → **API Controls** → **Domain-wide Delegation**
3. Add your service account with the required scopes
4. Configure push notifications through the Admin Console interface

## Step 4: Webhook URL Configuration

Your webhook endpoint is available at:
```
POST https://yourdomain.com/webhooks/google_groups
```

### Local Development

For local development, you can use a tool like ngrok to expose your local server:

```bash
# Install ngrok if you haven't already
# Then expose your Rails server
ngrok http 3000
```

Use the ngrok URL (e.g., `https://abc123.ngrok.io/webhooks/google_groups`) as your webhook URL in Google's configuration.

## Step 5: Testing the Webhook

### 5.1 Test Webhook Endpoint

You can test your webhook endpoint using curl:

```bash
# Test with a valid JWT token (you'll need to generate this)
curl -X POST https://yourdomain.com/webhooks/google_groups \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_JWT_TOKEN" \
  -d '{
    "eventType": "member_added",
    "groupId": "test-group@yourdomain.com",
    "member": {
      "email": "newmember@yourdomain.com",
      "role": "MEMBER"
    }
  }'
```

### 5.2 Test with Google Groups

1. Add a member to one of your Google Groups
2. Check your Rails logs for the webhook event
3. Verify the event is logged correctly

## Step 6: Security Considerations

### 6.1 JWT Verification

The webhook automatically verifies:
- **Signature**: Uses Google's public keys to verify the JWT signature
- **Issuer**: Ensures the token comes from Google (`https://accounts.google.com`)
- **Audience**: Verifies the token is intended for your webhook
- **Expiration**: Ensures the token hasn't expired

### 6.2 Secure Logging

The webhook logs exclude sensitive information:
- Authorization headers
- Cookies
- Other sensitive headers

Only the event payload and basic request information are logged.

### 6.3 Rate Limiting

Consider implementing rate limiting for your webhook endpoint to prevent abuse:

```ruby
# Add to your webhook controller if needed
before_action :rate_limit_webhook

private

def rate_limit_webhook
  # Implement rate limiting logic here
  # For example, using Redis or database-based rate limiting
end
```

## Step 7: Monitoring and Debugging

### 7.1 Log Monitoring

Monitor your Rails logs for webhook events:

```bash
# Tail the Rails logs to see webhook events in real-time
tail -f log/development.log | grep "Google Groups Webhook"
```

### 7.2 Error Handling

The webhook includes comprehensive error handling:
- Invalid JWT tokens return 401 Unauthorized
- Invalid JSON payloads return 400 Bad Request
- Processing errors return 500 Internal Server Error
- All errors are logged with full context

### 7.3 Health Check

You can add a health check endpoint for your webhook:

```ruby
# Add to routes.rb
get "webhooks/health", to: "webhooks#health"

# Add to webhooks_controller.rb
def health
  render json: { status: 'healthy', timestamp: Time.current }
end
```

## Troubleshooting

### Common Issues

1. **"Invalid token" errors**
   - Verify the audience in your credentials matches Google's configuration
   - Check that the JWT token hasn't expired
   - Ensure Google's public keys are accessible

2. **"Webhook not receiving events"**
   - Verify the webhook URL is publicly accessible
   - Check that push notifications are properly configured in Google Workspace
   - Ensure the service account has the correct permissions

3. **"Permission denied" errors**
   - Verify the service account has domain-wide delegation enabled
   - Check that the OAuth scopes include group management permissions
   - Ensure the admin user has sufficient privileges

### Debug Mode

Enable debug logging in your Rails application:

```ruby
# In config/environments/development.rb
config.log_level = :debug
```

## Next Steps

After setting up the webhook:

1. **Customize Event Processing**: Modify the `process_google_groups_event` method to handle events according to your business logic
2. **Add Database Storage**: Store webhook events in your database for audit trails
3. **Implement Notifications**: Send notifications when specific events occur
4. **Add Webhook Management**: Create an admin interface to manage webhook subscriptions

## Security Best Practices

1. **Regular Key Rotation**: Rotate your service account keys regularly
2. **Monitor Access**: Set up monitoring for unusual webhook activity
3. **HTTPS Only**: Always use HTTPS for webhook endpoints
4. **Input Validation**: Validate all incoming webhook payloads
5. **Rate Limiting**: Implement rate limiting to prevent abuse

## Support

If you encounter issues:

1. Check the Rails application logs for detailed error messages
2. Verify your Google Workspace configuration
3. Test the webhook endpoint manually
4. Review the Google Admin SDK documentation for webhook setup
