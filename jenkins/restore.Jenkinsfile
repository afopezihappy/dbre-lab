// Proves once a month that the backups can be restored. Changes nothing on the live database.
pipeline {
  agent { label 'worker' }
  options {
    lock("lab-${params.LAB}") // one job at a time on a lab
    disableConcurrentBuilds()
    timeout(time: 1, unit: 'HOURS')
    buildDiscarder(logRotator(numToKeepStr: '60'))
  }
  stages {
    stage('Lab files') {
      steps {
        script { currentBuild.displayName = "#${env.BUILD_NUMBER} ${params.LAB}" }
        sh 'jenkins/lab-files.sh pull "$LAB"'
      }
    }
    stage('Look at the live database') { steps { sh 'scripts/restore-test.sh expect' } }
    stage('Restore from S3') { steps { sh 'scripts/restore-test.sh restore' } }
    stage('Compare') { steps { sh 'scripts/restore-test.sh compare "$PROVE_RED"' } }
  }
  post {
    always {
      sh 'scripts/restore-test.sh report | tee restore-report.txt'
      archiveArtifacts 'restore-report.txt'
      sh 'aws s3 cp --only-show-errors restore-report.txt "s3://$FILES_BUCKET/restore-tests/$LAB/$(date -u +%Y%m%d-%H%M%S).txt"'
      script { currentBuild.description = sh(script: 'tail -1 restore-report.txt', returnStdout: true).trim() }
    }
    failure { sh 'jenkins/tell.sh "$LAB" "Jenkins: the restore test of $LAB failed" || true' }
  }
}
