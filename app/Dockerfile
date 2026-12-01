# Aplicação Java da Oficina Mecânica (JDBC). Usada pelo docker-compose: serviços "app" (menu em texto) e "testes".
FROM eclipse-temurin:21-jdk
WORKDIR /app
COPY lib/ lib/
COPY src/ src/
RUN mkdir -p out && javac -encoding UTF-8 -cp lib/postgresql-42.7.2.jar -d out src/oficina/*.java
ENTRYPOINT ["java", "-Dfile.encoding=UTF-8", "-Dstdout.encoding=UTF-8", "-cp", "lib/postgresql-42.7.2.jar:out", "oficina.Main"]
CMD ["console"]
