// The jobs. What they do is in the Jenkinsfiles, which Jenkins reads from GitHub at every run.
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
pipelineJob('failure-drill') {
  description('Breaks a lab on purpose, measures it, repairs it and checks it again. Refuses to start if the lab is not healthy.')
  parameters {
    choiceParam('SCENARIO', ['primary-failover', 'zone-loss', 'etcd-majority-lost', 'dropped-table', 'broken-replication',
      'slot-fills-disk', 'too-many-connections', 'rds-failover', 'all', 'repair'],
      'Causes a real fault. all: one after the other. repair: only repairs what a stopped drill left behind.')
    stringParam { name('LAB'); defaultValue('dbre-lab'); description('Name of the lab. Never a system that people use.'); trim(true) }
  }
  definition fromGit('jenkins/drill.Jenkinsfile')
}
pipelineJob('show-logs') {
  description('Shows the logs of all servers in one place. Changes nothing.')
  parameters {
    choiceParam('SERVER', ['all', 'pg1', 'pg2', 'pg3', 'etcd1', 'etcd2', 'etcd3', 'mon1', 'ops1'], 'Which server.')
    choiceParam('SERVICE', ['all', 'postgresql', 'patroni', 'pgbouncer', 'pgbackrest', 'etcd', 'alerts'], 'Which log.')
    choiceParam('LEVEL', ['problems', 'everything'], 'problems: errors, warnings and role changes.')
    stringParam { name('MINUTES'); defaultValue('60'); description('How far back.'); trim(true) }
    stringParam { name('LAB'); defaultValue('dbre-lab'); description('Name of the lab.'); trim(true) }
  }
  definition fromGit('jenkins/logs.Jenkinsfile')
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
