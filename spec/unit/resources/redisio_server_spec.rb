# frozen_string_literal: true

require 'spec_helper'

describe 'redisio_server' do
  step_into :redisio_server
  platform 'ubuntu', '24.04'

  before do
    version_output = 'Redis server v=7.4.8 sha=000:0 malloc=jemalloc-5.3.0 bits=64 build=00000000'

    stub_service_inactive('redis@6379')
    stub_service_inactive('redis@savetest')
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with('/usr/bin/redis-server').and_return(true)
    allow_any_instance_of(Chef::Mixin::ShellOut).to receive(:shell_out!).and_call_original
    allow_any_instance_of(Chef::Mixin::ShellOut).to receive(:shell_out!)
      .with('/usr/bin/redis-server -v')
      .and_return(double(stdout: version_output))
  end

  context 'with a default server instance' do
    recipe do
      redisio_server '6379' do
        package_install true
      end
    end

    it { is_expected.to create_directory('/etc/redis') }
    it { is_expected.to create_template('/etc/redis/6379.conf') }
    it 'leaves optional settings to Redis and preserves prior breadcrumb inputs' do
      expect(chef_run.template('/etc/redis/6379.conf').variables).not_to have_key(:server_directives)
      expect(chef_run.systemd_unit('redis@6379.service').content[:Service]).not_to have_key(:Restart)
    end

    it 'keeps readiness notifications for package installations' do
      unit = chef_run.systemd_unit('redis@6379.service')
      expect(unit.content[:Service]).to include(Type: 'notify')
      expect(unit.content[:Service][:ExecStart]).to end_with('--daemonize no')
    end

    it 'creates the runtime directory when the service starts' do
      expect(chef_run.systemd_unit('redis@6379.service').content[:Service]).to include(RuntimeDirectory: 'redis/6379')
    end

    it { is_expected.to create_systemd_unit('redis@6379.service') }
    it { is_expected.to enable_service('redis@6379') }
    it { is_expected.to start_service('redis@6379') }
  end

  context 'with a runtime directory under /run' do
    recipe do
      redisio_server '6379' do
        package_install true
        base_piddir '/run/redis'
      end
    end

    it 'uses the path relative to /run' do
      expect(chef_run.systemd_unit('redis@6379.service').content[:Service]).to include(RuntimeDirectory: 'redis/6379')
    end
  end

  context 'with a directory outside /run' do
    recipe do
      redisio_server '6379' do
        package_install true
        base_piddir '/srv/redis'
      end
    end

    it 'leaves the directory under Chef management' do
      expect(chef_run.systemd_unit('redis@6379.service').content[:Service]).not_to have_key(:RuntimeDirectory)
    end
  end

  context 'with an existing breadcrumb' do
    let(:config_path) { '/etc/redis/6379.conf' }
    let(:breadcrumb_path) { "#{config_path}.breadcrumb" }

    before do
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:exist?).with(config_path).and_return(true)
    end

    [
      'This file prevents the Chef cookbook from overwriting the redis config more than once',
      'This file prevents the chef cookbook from overwritting the redis config more than once',
    ].each do |legacy_marker|
      it "preserves the configuration while migrating #{legacy_marker.inspect}" do
        allow(File).to receive(:read).with(breadcrumb_path).and_return(legacy_marker)

        run = converge_server
        expect(run).not_to create_template(config_path)
        expect(run).to create_file(breadcrumb_path).with(content: /\A[0-9a-f]{64}\z/, mode: '0600')
      end
    end

    it 'renders a changed desired configuration and preserves it on subsequent runs' do
      allow(File).to receive(:read).with(breadcrumb_path).and_raise(Errno::ENOENT)
      previous_run = converge_server
      allow(File).to receive(:read).with(breadcrumb_path).and_return(previous_run.file(breadcrumb_path).content)

      expect(converge_server).not_to create_template(config_path)

      updated_run = converge_server(maxclients: 5000)
      expect(updated_run).to create_template(config_path)
      expect(updated_run).to render_file(config_path).with_content(/^maxclients 5000$/)
      expect(updated_run.template(config_path)).to notify('service[redis@6379]').to(:restart).delayed
      expect(updated_run.file(breadcrumb_path).content).not_to eq(previous_run.file(breadcrumb_path).content)
    end

    it 'recreates a missing configuration' do
      allow(File).to receive(:read).with(breadcrumb_path).and_raise(Errno::ENOENT)
      previous_run = converge_server
      allow(File).to receive(:read).with(breadcrumb_path).and_return(previous_run.file(breadcrumb_path).content)
      allow(File).to receive(:exist?).with(config_path).and_return(false)

      expect(converge_server).to create_template(config_path)
    end

    it 'refreshes the existing breadcrumb when protection is disabled for one run' do
      allow(File).to receive(:read).with(breadcrumb_path).and_raise(Errno::ENOENT)
      original_run = converge_server
      allow(File).to receive(:read).with(breadcrumb_path)
                                   .and_return(original_run.file(breadcrumb_path).content)

      override_run = converge_server(maxclients: 5000, breadcrumb: false)
      expect(override_run).to render_file(config_path).with_content(/^maxclients 5000$/)
      expect(override_run).to create_file(breadcrumb_path)
      expect(override_run.file(breadcrumb_path).content).not_to eq(original_run.file(breadcrumb_path).content)
      allow(File).to receive(:read).with(breadcrumb_path).and_return(override_run.file(breadcrumb_path).content)

      expect(converge_server(maxclients: 5000)).not_to create_template(config_path)
      expect(converge_server).to render_file(config_path).with_content(/^maxclients 10000$/)
    end

    it 'does not create a breadcrumb when protection is disabled and no breadcrumb exists' do
      allow(File).to receive(:read).with(breadcrumb_path).and_raise(Errno::ENOENT)

      run = converge_server(breadcrumb: false)
      expect(run).to create_template(config_path)
      expect(run).not_to create_file(breadcrumb_path)
    end

    def converge_server(maxclients: 10_000, breadcrumb: true)
      chef_runner_instance.converge_block do
        redisio_server '6379' do
          package_install true
          maxclients maxclients
          breadcrumb breadcrumb
        end
      end
    end
  end

  context 'with SELinux enabled and a custom source installation' do
    platform 'rocky', '9'

    before do
      allow_any_instance_of(Chef::Util::Selinux).to receive(:selinux_enabled?).and_return(true)
      allow_any_instance_of(Chef::Mixin::ShellOut).to receive(:shell_out).and_call_original
      allow_any_instance_of(Chef::Mixin::ShellOut).to receive(:shell_out)
        .with('matchpathcon', '-V', '/opt/redis/bin/redis-server')
        .and_return(double(exitstatus: 1))
    end

    recipe do
      redisio_server '6379' do
        install_dir '/opt/redis'
        version '7.4.8'
      end
    end

    it 'starts a foreground source build without waiting for a readiness notification' do
      unit = chef_run.systemd_unit('redis@6379.service')
      expect(unit.content[:Service]).to include(Type: 'simple')
      expect(unit.content[:Service][:ExecStart]).to end_with('--daemonize no --supervised no')
    end

    it 'labels the executable before starting the service' do
      expect(chef_run.find_resource(:selinux_fcontext, Regexp.escape('/opt/redis/bin/redis-server')).secontext).to eq('redis_exec_t')
      expect(chef_run).to run_execute('restore Redis executable context for /opt/redis/bin/redis-server')
      expect(chef_run.execute('restore Redis executable context for /opt/redis/bin/redis-server')).to notify('service[redis@6379]').to(:restart).delayed
    end
  end

  context 'with optional persistence and replication settings' do
    recipe do
      redisio_server '6379' do
        package_install true
        logfile 'stdout'
        replicaof address: 'primary.local', port: 6380
        replica_announce_ip '192.0.2.1'
        replica_announce_port 6378
        dynamic_hz true
        active_expire_effort 4
        lazyfree_lazy_eviction true
        lazyfree_lazy_expire false
        lazyfree_lazy_server_del true
        latency_monitor_threshold 0
        rdb_save_incremental_fsync false
        aof_use_rdb_preamble true
        restart_policy 'on-failure'
      end
    end

    it 'tracks the requested directives including explicit zero and false' do
      [
        'logfile ""', 'replicaof primary.local 6380', 'replica-announce-ip 192.0.2.1', 'replica-announce-port 6378',
        'dynamic-hz yes', 'active-expire-effort 4', 'lazyfree-lazy-eviction yes', 'lazyfree-lazy-expire no',
        'lazyfree-lazy-server-del yes', 'latency-monitor-threshold 0', 'rdb-save-incremental-fsync no', 'aof-use-rdb-preamble yes'
      ].each do |line|
        is_expected.to render_file('/etc/redis/6379.conf').with_content(/^#{Regexp.escape(line)}$/)
      end
      expect(chef_run.systemd_unit('redis@6379.service').content[:Service][:Restart]).to eq('on-failure')
    end

    it 'rejects out-of-range settings' do
      resource = chef_run.find_resource(:redisio_server, '6379')
      { active_expire_effort: 11, latency_monitor_threshold: -1, replica_announce_port: 65_536, restart_policy: 'sometimes' }.each do |key, value|
        expect { resource.public_send(key, value) }.to raise_error(Chef::Exceptions::ValidationFailed)
      end
    end
  end

  context 'when deleting a server with retained data' do
    recipe do
      redisio_server '6379' do
        package_install true
        preserve_data true
        action :delete
      end
    end

    it { is_expected.not_to delete_directory('/var/lib/redis') }
    it { is_expected.to delete_file('/etc/redis/6379.conf') }
  end

  context 'when retained data overlaps a runtime directory' do
    recipe do
      redisio_server '6379' do
        preserve_data true
        datadir '/var/run/redis/6379/storage'
        action :delete
      end
    end

    it { expect { chef_run }.to raise_error(ArgumentError, /retained data/) }
  end

  context 'with a named secondary instance' do
    recipe do
      redisio_server 'savetest' do
        package_install true
        port 16_379
        permissions '0640'
        save ['3600 1', '300 100', '60 10000']
        logfile '/var/log/redis/redis-16379.log'
      end
    end

    it { is_expected.to create_template('/etc/redis/savetest.conf').with(mode: '0640') }
    it { is_expected.to render_file('/etc/redis/savetest.conf').with_content(/save 3600 1/) }
    it { is_expected.to render_file('/etc/redis/savetest.conf').with_content(/save 300 100/) }
    it { is_expected.to render_file('/etc/redis/savetest.conf').with_content(/save 60 10000/) }
    it { is_expected.to create_file('/var/log/redis/redis-16379.log') }
  end
end
