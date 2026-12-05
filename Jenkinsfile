pipeline {
    /*
     * Конвейер выполняется на Windows Agent,
     * которому присвоена метка windows-java21-agent.
     */
    agent {
        label 'windows-java21-agent'
    }

    /*
     * Общие настройки Pipeline.
     */
    options {
        // Добавление временных меток в журнал.
        timestamps()
        // Запрет одновременного выполнения нескольких сборок этого Pipeline.
        disableConcurrentBuilds()
        // Хранение последних 20 запусков.
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }

    /*
     * Инструменты, настроенные в Manage Jenkins -> Global Tool Configuration.
     * Они гарантируют, что на агенте используется Java 21 и Maven 3.9.x,
     * даже если они не прописаны в системный PATH.
     */
    tools {
        jdk 'jdk21'
        maven 'maven3'
    }

    stages {
        /* Этап 1. Получение исходного кода. */
        stage('Checkout') {
            steps {
                echo 'Получение исходного кода из Git'
                script {
                    long startedAt = System.currentTimeMillis()
                    try {
                        checkout scm
                    } finally {
                        // Время фиксируется даже при ошибке этапа.
                        env.T_CHECKOUT_MS = (System.currentTimeMillis() - startedAt).toString()
                    }
                }
            }
        }

        /* Этап 2. Проверка программного окружения агента. */
        stage('Toolchain') {
            steps {
                script {
                    long startedAt = System.currentTimeMillis()
                    try {
                        echo 'Проверка Java'
                        bat 'java -version'
                        echo 'Проверка Maven'
                        bat 'mvn -version'
                        echo 'Проверка Git'
                        bat 'git --version'
                    } finally {
                        env.T_TOOLCHAIN_MS = (System.currentTimeMillis() - startedAt).toString()
                    }
                }
            }
        }

        /* Этап 3. Сборка приложения и выполнение тестов. */
        stage('Build and Verify') {
            steps {
                script {
                    long startedAt = System.currentTimeMillis()
                    try {
                        echo 'Запуск полной проверки проекта'
                        bat 'mvn -B -ntp clean verify'
                    } finally {
                        env.T_BUILD_MS = (System.currentTimeMillis() - startedAt).toString()
                    }
                }
            }
        }

        /* Этап 4. Формирование HTML-отчётов. */
        stage('Generate Reports') {
            steps {
                script {
                    long startedAt = System.currentTimeMillis()
                    try {
                        echo 'Формирование HTML-отчёта Surefire'
                        bat 'mvn -B -ntp surefire-report:report-only'
                        echo 'Формирование HTML-отчёта JaCoCo'
                        bat 'mvn -B -ntp jacoco:report'
                    } finally {
                        env.T_REPORTS_MS = (System.currentTimeMillis() - startedAt).toString()
                    }
                }
            }
        }
    }

    /*
     * Действия после выполнения Pipeline.
     */
    post {
        always {
            /* Публикация XML-отчётов тестирования. */
            junit(
                allowEmptyResults: true,
                testResults: 'target/surefire-reports/TEST-*.xml,target/failsafe-reports/TEST-*.xml'
            )

            /*
             * Индивидуальное задание № 14:
             * фиксация времени выполнения основных этапов Pipeline.
             */
            script {
                def rows = [
                    ['Checkout', env.T_CHECKOUT_MS],
                    ['Toolchain', env.T_TOOLCHAIN_MS],
                    ['Build and Verify', env.T_BUILD_MS],
                    ['Generate Reports', env.T_REPORTS_MS]
                ]

                long stagesTotal = 0
                def lines = ['stage,duration_ms,duration_s']

                rows.each { row ->
                    def stageName = row[0]
                    def rawValue = row[1]
                    long durationMs = ((rawValue ?: '0') as long)
                    stagesTotal += durationMs
                    long durationSec = durationMs.intdiv(1000)
                    lines << "${stageName},${durationMs},${durationSec}"
                }

                long totalMs = System.currentTimeMillis() - currentBuild.startTimeInMillis
                lines << "TOTAL,${totalMs},${totalMs.intdiv(1000)}"

                writeFile file: 'timing-report.csv', text: lines.join('\n') + '\n'
                echo "Timing report:\n" + lines.join('\n')
                currentBuild.description = "Stages ${stagesTotal.intdiv(1000)} s, " +
                        "total ${totalMs.intdiv(1000)} s"
            }

            /* Архивирование отчётов и диагностических материалов. */
            archiveArtifacts(
                artifacts: 'target/surefire-reports/**,target/failsafe-reports/**,target/site/**,timing-report.csv',
                allowEmptyArchive: true
            )
        }

        /* JAR архивируется только при успешной сборке. */
        success {
            archiveArtifacts(
                artifacts: 'target/task-manager-cicd-1.0.0.jar',
                fingerprint: true
            )
        }

        failure {
            echo 'Pipeline завершился с ошибкой.'
            echo 'Необходимо изучить Console Output и отчёты.'
        }

        unstable {
            echo 'Pipeline имеет статус UNSTABLE.'
            echo 'Необходимо проверить результаты тестирования.'
        }
    }
}
