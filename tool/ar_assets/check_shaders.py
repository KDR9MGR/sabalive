import re, subprocess, sys, os
glslc, d = sys.argv[1], sys.argv[2]   # usage: python3 check_shaders.py <glslc> <scratch dir>; run from the sabalive/ folder
def extract(path, name):
    src = open(path).read()
    m = re.search(r'(?:private )?const val %s = """(.*?)"""' % name, src, re.S)
    return m.group(1)
def translate(code, stage):
    code = code.replace('#extension GL_OES_EGL_image_external : require', '').replace('samplerExternalOES', 'sampler2D').replace('texture2D(', 'texture(')
    loc = [0]
    def nxt():
        loc[0] += 1; return loc[0] - 1
    if stage == 'vert':
        code = re.sub(r'attribute (\w+) (\w+);', lambda m: 'layout(location=%d) in %s %s;' % (nxt(), m.group(1), m.group(2)), code)
        code = re.sub(r'varying (\w+) (\w+);', lambda m: 'layout(location=%d) out %s %s;' % (nxt(), m.group(1), m.group(2)), code)
        head = '#version 450\n'
    else:
        code = re.sub(r'varying (\w+) (\w+);', lambda m: 'layout(location=%d) in %s %s;' % (nxt(), m.group(1), m.group(2)), code)
        code = code.replace('gl_FragColor', 'fragColor')
        head = '#version 450\nlayout(location=0) out vec4 fragColor;\n'
    ul = [100]
    def u(m):
        ul[0] += 1; return 'layout(location=%d) uniform %s' % (ul[0], m.group(1))
    code = re.sub(r'uniform ([^;]+;)', u, code)
    return head + code
jobs = [
  ('beauty_frag', 'android/app/src/main/kotlin/com/sabalive/in/beauty/BeautyVideoProcessor.kt', 'FRAGMENT', 'frag'),
  ('beauty_vert', 'android/app/src/main/kotlin/com/sabalive/in/beauty/BeautyVideoProcessor.kt', 'VERTEX', 'vert'),
  ('sprite_vert', 'android/app/src/main/kotlin/com/sabalive/in/ar/ArGl.kt', 'SPRITE_VERTEX', 'vert'),
  ('sprite_frag', 'android/app/src/main/kotlin/com/sabalive/in/ar/ArGl.kt', 'SPRITE_FRAGMENT', 'frag'),
  ('mesh_vert', 'android/app/src/main/kotlin/com/sabalive/in/ar/ArGl.kt', 'MESH_VERTEX', 'vert'),
  ('mesh_frag', 'android/app/src/main/kotlin/com/sabalive/in/ar/ArGl.kt', 'MESH_FRAGMENT', 'frag'),
  ('thumb_vert', 'android/app/src/main/kotlin/com/sabalive/in/ar/ArGl.kt', 'THUMB_VERTEX', 'vert'),
  ('thumb_frag', 'android/app/src/main/kotlin/com/sabalive/in/ar/ArGl.kt', 'THUMB_FRAGMENT', 'frag'),
]
ok = True
for name, path, const, stage in jobs:
    good = translate(extract(path, const), stage)
    open(f'{d}/{name}.{stage}', 'w').write(good)
    # a broken copy: an undefined name inside main
    bad = good.replace('void main() {', 'void main() {\n  float broken = notDefinedAnywhere;', 1)
    open(f'{d}/{name}_bad.{stage}', 'w').write(bad)
    g = subprocess.run([glslc, '--target-env=opengl', f'-fshader-stage={stage}', f'{d}/{name}.{stage}', '-o', '/dev/null'], capture_output=True, text=True)
    b = subprocess.run([glslc, '--target-env=opengl', f'-fshader-stage={stage}', f'{d}/{name}_bad.{stage}', '-o', '/dev/null'], capture_output=True, text=True)
    status = 'compiled' if g.returncode == 0 else 'FAILED: ' + g.stderr.strip()[:300]
    ctrl = 'broken copy rejected' if b.returncode != 0 else 'BROKEN COPY ACCEPTED (check is blind)'
    print(f'{name:12s} {status:10s} | {ctrl}')
    ok = ok and g.returncode == 0 and b.returncode != 0
print('ALL OK' if ok else 'PROBLEM')
