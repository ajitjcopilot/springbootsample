# Spring Boot Sample Application

A comprehensive Spring Boot application with MongoDB, Redis, RabbitMQ, and Vault integration.

## Features

- **Spring Boot 3.5** with Java 21
- **MongoDB** for data persistence
- **Redis** for caching
- **RabbitMQ** for message queuing
- **Vault** for secrets management
- **Profile-based** configuration (dev, beta, qa, prod)
- **Docker** and **Docker Compose** support
- **Actuator** endpoints for monitoring
- **Prometheus** and **Grafana** for metrics
- **OpenTelemetry** for distributed tracing

## Prerequisites

- Java 21+
- Maven 3.8+
- Docker and Docker Compose (for containerized deployment)
- MongoDB
- Redis
- RabbitMQ
- Vault (optional, for secrets management)

## Getting Started

### Local Development

1. **Clone the repository**
   ```bash
   git clone <repository-url>
   cd springbootsample
   ```

2. **Set up environment variables**
   ```bash
   cp .env.example .env
   # Edit .env with your configuration
   ```

3. **Run the application**
   ```bash
   # For development
   ./mvnw spring-boot:run -Dspring-boot.run.profiles=dev
   ```

### Profiles

The application supports multiple profiles:

- **dev**: Development environment with H2 console and detailed logging
- **beta**: Beta testing environment
- **qa**: QA testing environment
- **prod**: Production environment

### Building the Application

```bash
# Build the application
./mvnw clean package

# Run with a specific profile
java -jar target/spring-boot-sample.jar --spring.profiles.active=dev
```

### Docker Compose

```bash
# Start all services
# docker-compose up -d

# Stop all services
# docker-compose down
```

## API Documentation

- **Swagger UI**: http://localhost:8080/swagger-ui.html
- **Actuator Endpoints**: http://localhost:8080/actuator

## Monitoring

- **Prometheus**: http://localhost:9090
- **Grafana**: http://localhost:3000
- **Vault UI**: http://localhost:8200

## Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
