# redisio_server

Manages a single Redis server instance, including config, systemd unit, runtime directories, and service state.

## Actions

- `:create`: Creates the instance config and starts the service
- `:delete`: Stops the service and removes instance-specific artifacts

## Properties

- `instance_name` (`String`, default: name): Instance identifier used in service/config naming
- `package_install` (`Boolean`, default: `false`): Whether package install conventions should be used for binaries
- `install_dir` (`String`, default: `nil`): Alternate source install prefix
- `bin_path` (`String`, default: derived): Binary directory override
- `port` (`String`, `Integer`, default: `6379`): Listening port
- `name_override` (`String`, default: `nil`): Alternate config/service name when needed for compatibility
- `configdir` (`String`, default: `/etc/redis`): Config directory
- `datadir` (`String`, default: `/var/lib/redis`): Data directory
- `user` (`String`, default: `redis`): Service user
- `group` (`String`, default: `redis`): Service group
- `permissions` (`String`, default: `0644`): Mode for the rendered config file
- `save` (`Array`, `String`, default: `nil`): Save directives for the instance
- `logfile` (`String`, default: `nil`): Optional log file path
- `maxclients` (`Integer`, default: `10000`): Max connected clients
- `maxmemory` (`String`, default: `nil`): Max memory or percentage string
- `requirepass` (`String`, default: `nil`): Optional auth password
- `masterauth` (`String`, default: `nil`): Optional replication auth password
- `data_bag_name`, `data_bag_item`, `data_bag_key` (`String`): Optional data bag lookup for passwords
- `breadcrumb` (`Boolean`, default: `true`): Preserve the Redis configuration when Chef template inputs are unchanged

## Configuration updates

With `breadcrumb true`, Chef records a fingerprint of the configuration inputs. Subsequent runs preserve the existing configuration until those inputs change. Chef renders the configuration if the file is missing. When the generated file changes, Chef schedules a Redis restart. A re-render replaces Redis runtime edits that were saved to the same file.

On the first run with a legacy breadcrumb and an existing configuration file, Chef records the current inputs and preserves the existing file. To apply inputs already changed before upgrading or to pick up a template edit at the same source path, use `breadcrumb false` for a converge. Chef refreshes an existing breadcrumb with the inputs it applies during that run.

## Examples

### Create the primary instance

```ruby
redisio_server '6379' do
  package_install true
end
```

### Create a named secondary instance

```ruby
redisio_server 'savetest' do
  package_install true
  port 16_379
  permissions '0640'
  save ['3600 1', '300 100', '60 10000']
  logfile '/var/log/redis/redis-16379.log'
end
```

## Redis server controls

Each optional directive below is omitted until set. The same property names
work in `redisio_configure` defaults and individual server entries. Use Redis 6
or later with these controls. An explicit `false` writes `no`.

| Property | Effect |
| --- | --- |
| `dynamic_hz` | Adapt the background task frequency to client load. |
| `active_expire_effort` | Choose expiry work from 1 to 10. |
| `lazyfree_lazy_eviction` | Release evicted keys in the background. |
| `lazyfree_lazy_expire` | Release expired keys in the background. |
| `lazyfree_lazy_server_del` | Release replaced keys in the background. |
| `latency_monitor_threshold` | Record events at or above this many milliseconds. Zero disables monitoring. |
| `rdb_save_incremental_fsync` | Sync RDB snapshot writes incrementally. |
| `aof_use_rdb_preamble` | Start rewritten append-only files with an RDB preamble. |
| `replica_announce_ip` | Advertise a replica address to the primary. |
| `replica_announce_port` | Advertise a replica port from 1 to 65535. |
| `restart_policy` | Set systemd Restart to `no`, `on-failure` or `always`. |

Use `logfile 'stdout'` or an empty string for standard output. The `replicaof`
hash accepts either symbols or strings for `address` and `port`.

## Retaining data on removal

Use `preserve_data true` with `redisio_server` and `action :delete` to leave
the data directory in place. The default is still to delete it. Keep retained
data separate from the runtime directory. Service, configuration and log files
are still removed.

## Access and client memory

These optional settings apply to Redis 7.2 and can also be passed through
`redisio_configure`. Omitted properties use the Redis configuration default.

| Property | Effect |
| --- | --- |
| `acllog_max_len` | Set the maximum number of ACL log entries. Zero disables the log. |
| `acl_pubsub_default` | Set the default channel permissions for new ACL users. |
| `masteruser` | Authenticate the replica with this primary ACL username and `masterauth`. |
| `maxmemory_clients` | Limit aggregate client memory in bytes. Zero disables client eviction. |
