# task-manager-cicd

Учебное Java-приложение для лабораторных работ по CI/CD.

## Стек

- Java 21
- Spring Boot 3.5.16
- Maven
- JUnit 5, Spring Boot Test
- Surefire, Failsafe, JaCoCo

## Сборка и тесты

```powershell
mvn -B -ntp clean verify
```

Ожидаемый результат: 14 модульных и 11 интеграционных тестов, `BUILD SUCCESS`.

## Запуск

```powershell
mvn spring-boot:run
```

Приложение доступно на `http://localhost:8080`, REST API — `/api/tasks`.

## CI

- `Jenkinsfile` — декларативный Jenkins Pipeline.
- `.github/workflows/ci.yml` — базовый GitHub Actions Workflow.
- `.github/workflows/pr-quality.yml` — контроль качества для Pull Request.
