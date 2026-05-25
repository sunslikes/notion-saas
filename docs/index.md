# Notion-SaaS Documentation

Welcome to the Notion-SaaS documentation!

## Quick Links

- [Development Setup](./development.md)
- [API Documentation](./api.md)

## Architecture

Notion-SaaS is built using a microservices architecture with the following components:

- **Tenant Service**: Manages multi-tenant organization and workspace
- **Auth Service**: Handles authentication and authorization
- **Document Service**: Manages documents and blocks
- **Collab Gateway**: WebSocket-based real-time collaboration
