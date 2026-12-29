// Breaks a lab on purpose, measures it, repairs it and checks it again. One scenario, or all of them one after the other.
def one(String name) {
  withEnv(["SCENARIO_NOW=${name}"]) {
    sh 'scripts/drill.sh "$(cat .lab/profile)" "$SCENARIO_NOW"; code=$?; cat .lab/drill-report.txt >> drill-report.txt; exit $code'
  }
}
pipeline {
  agent { label 'worker' }
  options {
    lock("lab-${params.LAB}")
    disableConcurrentBuilds()
    timeout(time: 90, unit: 'MINUTES')
    buildDiscarder(logRotator(numToKeepStr: '100'))
  }
  stages {
    stage('Lab files') {
      steps {
        script { currentBuild.displayName = "#${env.BUILD_NUMBER} ${params.SCENARIO} ${params.LAB}" }
        sh 'jenkins/lab-files.sh pull "$LAB"'
      }
    }
    stage('Drill') {
      steps {
        script {
          def all = ['primary-failover', 'zone-loss', 'etcd-majority-lost', 'dropped-table', 'broken-replication',
                     'slot-fills-disk', 'too-many-connections', 'rds-failover']
          def names = params.SCENARIO == 'all' ? all : [params.SCENARIO]
          for (name in names) { stage(name) { one(name) } } // the first failure ends the job
        }
      }
    }
  }
  post {
    always {
      // After an error, or when somebody stopped the job in the middle: the lab must not stay broken.
      sh 'if [ -e .lab/drill-open ]; then scripts/drill.sh "$(cat .lab/profile)" repair; cat .lab/drill-report.txt >> drill-report.txt; fi'
      sh 'touch drill-report.txt'
      archiveArtifacts artifacts: 'drill-report.txt', allowEmptyArchive: true
      sh 'aws s3 cp --only-show-errors drill-report.txt "s3://$FILES_BUCKET/logs/$LAB/drill-$BUILD_NUMBER/drill-report.txt"'
      script { currentBuild.description = sh(script: 'grep -E "longest gap|^RESULT" drill-report.txt | sed -E "s/^ *\\"//; s/ \\(.*//" | tail -2 | paste -sd " " -', returnStdout: true).trim() }
    }
    failure { sh 'jenkins/tell.sh "$LAB" "Jenkins: drill $SCENARIO on $LAB failed" || true' }
  }
}
