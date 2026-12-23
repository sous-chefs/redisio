# frozen_string_literal: true

redisio_install 'default' do
  package_install true
  default_release 'bookworm' if platform?('debian') && node['platform_version'].to_i == 12
end

redisio_server '6379' do
  package_install true
end

redisio_server 'savetest' do
  package_install true
  port 16_379
  restart_policy 'on-failure'
  lazyfree_lazy_expire true
  lazyfree_lazy_eviction false
  lazyfree_lazy_server_del true
  latency_monitor_threshold 12
  rdb_save_incremental_fsync true
  aof_use_rdb_preamble false
  dynamic_hz true
  active_expire_effort 3
  unixsocket '/var/run/redis/savetest/redis.sock'
  permissions '0640'
  save ['3600 1', '300 100', '60 10000']
  logfile '/var/log/redis/redis-16379.log'
end
