pipeline {
    agent { label 'capstone' }
    triggers { pollSCM('H/2 * * * *') }
    options {
        timeout(time: 35, unit: 'MINUTES')
        disableConcurrentBuilds()
        timestamps()
    }
    parameters {
        choice(name: 'ACTION', choices: ['deploy', 'rollback', 'uninstall', 'status'], description: 'Application release action')
        choice(name: 'APP_THEME', choices: ['emerald', 'amber'], description: 'Visible release theme')
        booleanParam(name: 'FAIL_READINESS', defaultValue: false, description: 'Class exercise: unhealthy candidate; first deploy a healthy release')
        string(name: 'ROLLBACK_REVISION', defaultValue: '', description: 'Existing Helm revision, used only for rollback')
    }
    stages {
        stage('Validate and test') {
            steps {
                sh 'test "$GIT_BRANCH" = origin/main'
                sh 'mkdir -p reports; rm -f reports/*.json reports/*.txt reports/*.tgz'
                sh 'node --check app/server.mjs; node --check app/public/app.js; node --test app/test/*.test.mjs'
                sh 'helm lint charts/cloudcart'
            }
        }
        stage('Build and container test') {
            when { expression { params.ACTION == 'deploy' } }
            steps { sh 'bash ci/scripts/build.sh' }
        }
        stage('Vulnerability gate') {
            when { expression { params.ACTION == 'deploy' } }
            steps { sh 'bash ci/scripts/scan.sh' }
        }
        stage('Push approved image to ECR') {
            when { expression { params.ACTION == 'deploy' } }
            steps { sh 'bash ci/scripts/with-role.sh app bash ci/scripts/push.sh' }
        }
        stage('Helm release') {
            steps { sh 'bash ci/scripts/with-role.sh app bash ci/scripts/release.sh "$ACTION"' }
        }
    }
    post {
        always { archiveArtifacts artifacts: 'reports/*.json,reports/*.txt,reports/*.tgz', allowEmptyArchive: true }
        failure {
            sh script: 'bash ci/scripts/with-role.sh app bash ci/scripts/diagnostics.sh', returnStatus: true
            archiveArtifacts artifacts: 'reports/*.txt,reports/*.json', allowEmptyArchive: true
            echo 'Inspect the first failed stage. A failed Helm upgrade attempts rollback; an HTTP smoke failure explicitly rolls back when a prior release exists.'
        }
    }
}
