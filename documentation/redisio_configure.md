# redisio_configure

Compatibility wrapper that expands the legacy `default_settings` plus `servers` payload into one `redisio_server` resource per instance.

## Actions

- `:create`: Creates all server instances from the payload

## Properties

- `version` (`String`, default: `nil`): Redis version override
- `base_piddir` (`String`, default: `/var/run/redis`): Base pid directory
- `user` (`String`, default: `redis`): Default user fallback
- `group` (`String`, default: `redis`): Default group fallback
- `default_settings` (`Hash`, default: `{}`): Shared settings merged into every server definition
- `servers` (`Array`, default: `nil`): Server definitions; `nil` creates one default `6379` instance
- `package_install` (`Boolean`, default: `false`): Package install compatibility hint
- `package_name`, `install_dir`, `bin_path`: Compatibility hints for downstream server resources

An entry without a name or port uses `6379` as its instance name and port.
Per-server values override shared [server controls](redisio_server.md#redis-server-controls),
including explicit `false` and `0`.

## Examples

```ruby
redisio_configure 'default' do
  package_install true
  servers [
    { 'port' => 6379 },
    { 'name' => 'savetest', 'port' => 16_379, 'permissions' => '0640' },
  ]
end
```

## Environment command aliases

Set `redisio.rename_commands` in environment attributes to supply aliases to
instances created by this wrapper. A `rename_commands` entry in `default_settings`
or a server replaces that map. An empty map clears inherited aliases for that instance.
