// The jobs. What they do is in the two Jenkinsfiles, which Jenkins reads from GitHub at every run.
def fromGit = { file ->
  return {
    cpsScm {
      scm { git { remote { url(System.getenv('REPO_URL')) }; branch(System.getenv('REPO_BRANCH')) } }
      scriptPath(file)
      lightweight(true)
    }
  }
}
pipelineJob('database-lab') {
  description('Checks a running lab, or builds one.')
  parameters {
    choiceParam('ACTION', ['check', 'build'],
      'check: tests a running lab, changes nothing. build: creates servers on AWS, about 13 USD a day (estimate).')
    stringParam { name('LAB'); defaultValue('dbre-lab'); description('Name of the lab.'); trim(true) }
  }
  definition fromGit('jenkins/Jenkinsfile')
}
pipelineJob('monthly-restore') {
  description('Restores the backup on a new server and compares every table with the live database. Runs on the first day of every month.')
  parameters {
    stringParam { name('LAB'); defaultValue('dbre-lab'); description('Name of the lab.'); trim(true) }
    booleanParam('PROVE_RED', false, 'Changes one row in the restored copy. The job must then fail. Tests the test.')
  }
  properties { pipelineTriggers { triggers { cron { spec('H 6 1 * *') } } } }
  definition fromGit('jenkins/restore.Jenkinsfile')
}
