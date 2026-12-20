"""Exercise release failure paths with stub AWS/Helm/Docker tools; no cloud calls."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
DIGEST = 'sha256:' + 'a' * 64
COMMIT = '0123456789abcdef0123456789abcdef01234567'
MOCK = r'''#!/usr/bin/env python3
import json,os,sys
from pathlib import Path
tool=Path(sys.argv[0]).name
args=sys.argv[1:]
with open(os.environ['MOCK_LOG'],'a') as f: f.write(json.dumps({'tool':tool,'args':args,'kubeconfig':os.environ.get('KUBECONFIG')})+'\n')
if tool=='aws':
 if args[:2]==['sts','assume-role']: print(json.dumps({'Credentials':{'AccessKeyId':'fixture-access','SecretAccessKey':'fixture-secret','SessionToken':'fixture-session'}}))
 elif args[:2]==['sts','get-caller-identity']: print('123456789012')
 elif args[:2]==['ecr','get-login-password']: print('fixture-registry-password')
 elif args[:2]==['ecr','describe-images']: print('sha256:'+'a'*64)
elif tool=='helm':
 if args[0]=='list': print(json.dumps([{'name':'cloudcart','revision':'2','status':'deployed'}]))
 elif args[0]=='history': print(json.dumps([{'revision':1,'status':'superseded'},{'revision':2,'status':'deployed'},{'revision':3,'status':'failed'}]))
 elif args[0]=='upgrade': sys.exit(int(os.environ.get('MOCK_HELM_RC','0')))
elif tool=='kubectl':
 if 'jsonpath=' in ' '.join(args): print('classroom.invalid')
 elif '--ignore-not-found' in args: print('')
elif tool=='curl':
 if os.environ.get('MOCK_HTTP_FAIL')=='true': sys.exit(7)
 if '/api/info' in args[-1]: print(json.dumps({'version':'1.0.0','commit':'0123456789abcdef0123456789abcdef01234567','ready':True}))
 else: print(json.dumps({'total':159800}))
elif tool=='docker' and args[0]=='login': sys.stdin.read()
sys.exit(0)
'''


class PipelineContracts(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='capstone-contract-')
        self.addCleanup(self.temp.cleanup)
        self.cwd = Path(self.temp.name)
        shutil.copytree(ROOT / 'ci', self.cwd / 'ci')
        (self.cwd / 'config').mkdir()
        shutil.copyfile(ROOT / 'config/environment.example.json', self.cwd / 'config/environment.json')
        (self.cwd / 'reports').mkdir()
        (self.cwd / 'reports/cloudcart-0.1.0.tgz').write_bytes(b'fixture-chart')
        (self.cwd / 'reports/release.json').write_text(json.dumps({'repository':'123456789012.dkr.ecr.ap-south-1.amazonaws.com/devops49-s24-cloudcart','digest':DIGEST,'version':'1.0.0','commit':COMMIT}))
        (self.cwd / 'reports/candidate.json').write_text(json.dumps({'localImage':'classroom:checked','tag':'checked-1','version':'1.0.0','commit':COMMIT}))
        binary = self.cwd / 'bin'
        binary.mkdir()
        for tool in ['aws', 'helm', 'kubectl', 'curl', 'docker', 'sleep']:
            script = binary / tool
            script.write_text(MOCK)
            script.chmod(0o755)
        self.log = self.cwd / 'commands.jsonl'
        self.env = os.environ.copy()
        self.env.update(PATH=str(binary)+os.pathsep+self.env['PATH'], MOCK_LOG=str(self.log), BUILD_NUMBER='1', APP_THEME='emerald', FAIL_READINESS='false')

    def run_script(self, script, *args, **env):
        config = self.env.copy()
        config.update(env)
        result = subprocess.run(['bash', 'ci/scripts/'+script, *args], cwd=self.cwd, env=config, capture_output=True, text=True)
        commands = [json.loads(line) for line in self.log.read_text().splitlines()]
        return result, commands

    def test_deploy_uses_digest_and_helm_failure_policy(self):
        result, commands = self.run_script('release.sh', 'deploy')
        self.assertEqual(result.returncode, 0, result.stderr)
        upgrade = next(c['args'] for c in commands if c['tool']=='helm' and c['args'][0]=='upgrade')
        self.assertIn('image.digest='+DIGEST, upgrade)
        self.assertIn('--rollback-on-failure', upgrade)
        self.assertFalse(any(c['tool']=='docker' for c in commands))

    def test_failed_upgrade_stays_failed(self):
        result, commands = self.run_script('release.sh', 'deploy', MOCK_HELM_RC='9', FAIL_READINESS='true')
        self.assertEqual(result.returncode, 9)
        upgrade = next(c['args'] for c in commands if c['tool']=='helm' and c['args'][0]=='upgrade')
        self.assertIn('app.ready=false', upgrade)
        self.assertFalse(any(c['tool']=='curl' for c in commands))

    def test_public_smoke_failure_rolls_back_successful_revision(self):
        result, commands = self.run_script('release.sh', 'deploy', MOCK_HTTP_FAIL='true')
        self.assertEqual(result.returncode, 1)
        rollback = next(c['args'] for c in commands if c['tool']=='helm' and c['args'][0]=='rollback')
        self.assertEqual(rollback[:3], ['rollback','cloudcart','2'])

    def test_reject_failed_manual_rollback_target(self):
        result, commands = self.run_script('release.sh', 'rollback', ROLLBACK_REVISION='3')
        self.assertEqual(result.returncode, 2)
        self.assertFalse(any(c['tool']=='helm' and c['args'][0]=='rollback' for c in commands))

    def test_push_retags_checked_image_without_rebuilding(self):
        result, commands = self.run_script('push.sh')
        self.assertEqual(result.returncode, 0, result.stderr)
        tag = next(c['args'] for c in commands if c['tool']=='docker' and c['args'][0]=='tag')
        self.assertEqual(tag[1], 'classroom:checked')
        self.assertFalse(any(c['tool']=='docker' and c['args'][0] in ['build','buildx'] for c in commands))
        self.assertEqual(json.loads((self.cwd/'reports/release.json').read_text())['digest'], DIGEST)

    def test_role_wrapper_preserves_failure_and_removes_temporary_files(self):
        result, commands = self.run_script('with-role.sh', 'app', 'bash', '-c', 'exit 7')
        self.assertEqual(result.returncode, 7)
        private_path = next(c['kubeconfig'] for c in commands if c['kubeconfig'])
        self.assertFalse(Path(private_path).parent.exists())
        self.assertNotIn('fixture-secret', result.stdout + result.stderr)


if __name__ == '__main__':
    unittest.main()
