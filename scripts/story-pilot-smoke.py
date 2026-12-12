import pathlib, socket, subprocess, sys, tempfile, time
binary = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "zig-out/bin/cecilia").resolve()
good='''.{ .story_pilot = .{
.player_uid = 7, .quest_type = 1, .available_state = 1, .active_state = 2,
.introduction = .{ .quest_id = 123, .accept = .{.section_id=2,.npc_tag_id=11,.interact_id=2001}, .finish = .{.section_id=2,.npc_tag_id=11,.interact_id=2002} },
.follow_up = .{ .quest_id = 124, .accept = .{.section_id=2,.npc_tag_id=11,.interact_id=2003}, .finish = .{.section_id=2,.npc_tag_id=11,.interact_id=2004} },
} }'''
with tempfile.TemporaryDirectory() as d:
    d=pathlib.Path(d)
    for name,cfg,ok in [('legacy','.{ }',True),('pilot',good,True),('duplicate-trigger',good.replace('2004','2003'),False)]:
        c=d/(name+'.zon')
        c.write_text(cfg)
        def free():
            with socket.socket() as s:
                s.bind(('127.0.0.1',0)); return s.getsockname()[1]
        http,gate=free(),free()
        while http==gate: gate=free()
        cmd=[str(binary),'serve',f'--config-path={c}',f'--storage-path={d/name}',f'--http-listen-address=127.0.0.1:{http}',f'--gate-listen-address=127.0.0.1:{gate}']
        with subprocess.Popen(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT) as p:
            try:
                if not ok:
                    out=p.communicate(timeout=4)[0]
                    assert p.returncode and b'invalid story_pilot' in out,(p.returncode,out)
                else:
                    end=time.monotonic()+4
                    for port in [http,gate]:
                        while True:
                            try:
                                with socket.create_connection(('127.0.0.1',port),timeout=.1): break
                            except OSError:
                                if p.poll() is not None: raise RuntimeError(p.communicate()[0].decode())
                                if time.monotonic()>end: raise
                                time.sleep(.04)
                    assert not list((d/name).rglob('*.story'))
                print('PASS',name)
            finally:
                if p.poll() is None: p.terminate()
