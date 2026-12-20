# Stage 1: build the jar with the Maven wrapper (no Maven install needed)
FROM eclipse-temurin:21-jdk AS build
WORKDIR /app
COPY .mvn .mvn
COPY mvnw pom.xml ./
RUN chmod +x mvnw && ./mvnw -q dependency:go-offline
COPY src src
# Tests need a running database, so they are skipped during the image build
RUN ./mvnw -q -DskipTests package

# Stage 2: small image that only runs the jar
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/backend-*.jar app.jar
EXPOSE 8081
ENTRYPOINT ["java", "-jar", "app.jar"]
