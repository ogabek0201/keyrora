"""Лёгкая версия ролика для README: кодирует x264 из Blender, он аккуратнее встроенного кодировщика на тёмном фоне.
    blender -b --factory-startup -P light.py -- <папка кадров> <audio.wav> <out.mp4> <кбит/с видео>
"""
import bpy, os, sys
src, wav, dst, rate = sys.argv[sys.argv.index('--') + 1:]; src = os.path.abspath(src); fs = sorted(f for f in os.listdir(src) if f.endswith('.jpg')); sc = bpy.context.scene
sc.render.fps = 30; sc.render.resolution_x, sc.render.resolution_y = 1920, 1080; sc.render.resolution_percentage = 100; sc.frame_start = 1; sc.frame_end = len(fs)
sc.view_settings.view_transform = 'Standard'; sc.render.use_sequencer = True; sc.render.dither_intensity = 0; se = sc.sequence_editor_create(); st = se.strips
im = st.new_image('v', f'{src}/{fs[0]}', 1, 1); [im.elements.append(f) for f in fs[1:]]; st.new_sound('a', os.path.abspath(wav), 2, 1)
r = sc.render; r.image_settings.media_type = 'VIDEO'; r.image_settings.file_format = 'FFMPEG'; f = r.ffmpeg; f.format = 'MPEG4'; f.codec = 'H264'; f.constant_rate_factor = 'NONE'; f.ffmpeg_preset = 'BEST'; f.gopsize = 240; f.use_max_b_frames = True; f.max_b_frames = 5
f.video_bitrate = int(rate); f.minrate = 0; f.maxrate = 12000; f.buffersize = 16000; f.audio_codec = 'AAC'; f.audio_bitrate = 160; f.audio_mixrate = 48000; f.audio_channels = 'STEREO'
r.filepath = os.path.abspath(dst); r.use_file_extension = False; bpy.ops.render.render(animation=True); print('LIGHT', os.path.basename(dst), os.path.getsize(r.filepath), 'bytes')
