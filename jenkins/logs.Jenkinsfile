// Shows the logs of a lab in one place. Changes nothing.
pipeline {
  agent { label 'worker' }
  options {
    timeout(time: 20, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '50'))
  }
  stages {
    stage('Lab files') {
      steps {
        script { currentBuild.displayName = "#${env.BUILD_NUMBER} ${params.SERVER} ${params.SERVICE}" }
        sh 'jenkins/lab-files.sh pull "$LAB"'
      }
    }
    stage('Logs') { steps { sh 'scripts/logs.sh "$SERVER" "$SERVICE" "$MINUTES" "$LEVEL" | tee logs.txt' } }
  }
  post { always { archiveArtifacts artifacts: 'logs.txt', allowEmptyArchive: true } }
}
