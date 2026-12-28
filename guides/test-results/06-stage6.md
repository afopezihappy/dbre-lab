# Alerts

Raw output of the real runs. Addresses and account numbers are replaced by words in brackets.

## alerts

````text
        TARGETS 24 of 24 up
        RULE ERRORS none
        FIRED 27 of 27
          yes BackupTooOld           first 13:56:21 UTC
          yes BlockedSessions        first 14:14:41 UTC
          yes CertificateEnds        first 13:46:51 UTC
          yes ConnectionsNearLimit   first 13:48:51 UTC
          yes DiskAlmostFull         first 13:47:11 UTC
          yes DiskFillsSoon          first 13:47:21 UTC
          yes EtcdMemberDown         first 13:54:41 UTC
          yes IdleInTransaction      first 13:48:31 UTC
          yes LeaderChanged          first 14:03:51 UTC
          yes LongQuery              first 13:49:01 UTC
          yes NoSyncStandby          first 14:01:41 UTC
          yes PgBouncerDown          first 13:54:31 UTC
          yes PostgresDown           first 06:59:21 UTC
          yes PrimaryMissing         first 14:03:21 UTC
          yes RdsDiskLow             first 13:56:21 UTC
          yes ReplicaBehind          first 14:14:41 UTC
          yes SlotInactive           first 13:55:11 UTC
          yes SlotKeepsWal           first 13:55:01 UTC
          yes SlotLost               first 14:00:11 UTC
          yes SubscriptionDown       first 13:54:41 UTC
          yes TargetDown             first 06:59:41 UTC
          yes TelemetryStale         first 06:59:31 UTC
          yes TimescaleJobFailed     first 14:14:41 UTC
          yes WalArchiveFailing      first 13:48:21 UTC
          yes WriteErrorBudgetBurn   first 06:59:11 UTC
          yes WritesSlow             first 08:13:31 UTC
          yes XidAgeHigh             first 13:56:31 UTC
        notifications_total 70.0
        notifications_failed_total 0.0
        exit code 0
        217 queries checked 0 empty. RESULT: PASS
        exit code 0
````
