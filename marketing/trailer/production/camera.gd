extends SceneTree
# 60 Hz plates. The game drives all shot paths and poses. Time remapping,
# macro lenses, lighting, spray and finishing the drop into the cup are for film only.
const Main=preload("res://game/main.gd")
const FPS=60
var g:Node3D
var vp:SubViewport
var cam:Camera3D
var lens:ShaderMaterial
var dest="/private/tmp/bbcut/frames"
var preview=false
var stride=1
var start=0
var end=2400
var focus:Vector3
var path:Array=[]
var pin:Vector3
var cup:Vector3
var sun:DirectionalLight3D
var fx=[]
var output_t0:int
var did=0
var hud_layer:CanvasLayer
var select=[]
var splash_at=Vector3(.47,-2.589067,-117.16)

func _initialize():
	call_deferred("run")

func run():
	for arg in OS.get_cmdline_user_args():
		var kv=arg.split("=")
		match kv[0]:
			"out":dest=kv[1]
			"preview":preview=true;stride=int(kv[1])
			"start":start=int(kv[1])
			"end":end=int(kv[1])
			"pick":select=Array(kv[1].split(",")).map(func(x):return int(x))
	DirAccess.make_dir_recursive_absolute(dest)
	vp=SubViewport.new()
	vp.size=Vector2i(960,540) if preview else Vector2i(1920,1080)
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	vp.msaa_3d=Viewport.MSAA_4X
	root.add_child(vp)
	g=Main.new()
	g.sound_enabled=false
	g.preferences_path=dest+"/cinema.cfg"
	g.leaderboard_path=dest+"/dummy.json"
	g.records_enabled=false
	vp.add_child(g)
	g.music.stop()
	g.set_process(false);g.set_physics_process(false)
	g.set_process_input(false)
	g.qa_mode=true;g.qa_step=1
	g.player_count=1;g.round_length=3;g.tees=0;g.mode=0;g.player_tags[0]="RORY"
	g.start_round()
	cam=g.camera
	hud_layer=g.hud.get_parent()
	hud_layer.transform=Transform2D.IDENTITY.scaled(Vector2.ONE*(vp.size.y/800.0))
	hud_layer.offset=Vector2(vp.size.x*.05,0)
	g.hud.hide()
	sun=g.sun
	sun.light_color=Color("fff0cb")
	sun.light_energy=.87
	sun.rotation_degrees=Vector3(-38,-37,0)
	sun.directional_shadow_max_distance=120
	sun.directional_shadow_blend_splits=true
	var env=vp.find_world_3d().environment
	env.ambient_light_color=Color("c3dbfe")
	env.ambient_light_energy=.47
	env.fog_light_color=Color("ffeed7")
	env.fog_density=.00082
	g.ball.mesh.radial_segments=80
	g.ball.mesh.rings=48
	g.ball.material_override=ShaderMaterial.new()
	g.ball.material_override.shader=load("res://marketing/trailer/production/cover.gdshader")
	g.ball.material_override.set_shader_parameter("dimples",load("res://game/assets/landscape/ball-dimples.png"))
	var screen=MeshInstance3D.new()
	screen.mesh=QuadMesh.new();screen.mesh.size=Vector2(2,2)
	screen.extra_cull_margin=16384
	screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.ignore_occlusion_culling=true
	lens=ShaderMaterial.new()
	lens.shader=load("res://marketing/trailer/production/lens.gdshader")
	lens.render_priority=123
	screen.material_override=lens
	cam.add_child(screen)
	await process_frame
	output_t0=Time.get_ticks_msec()
	for shot in [0,1,2,3,4,5,6,7,8,9,10]:
		var span=[[0,279],[324,600],[600,720],[960,1290],[1290,1470],[1290,1470],[1290,1470],[1290,1470],[1470,1650],[1650,2040],[2040,2400]][shot]
		var a=maxi(span[0],start)
		var b=mini(span[1],end)
		if b<=a:continue
		if select and not shot in select:continue
		vp.size.x=roundi(vp.size.y*(.63 if shot in [4,5,6,7] else 16./9.))
		prepare(shot)
		await process_frame
		await process_frame
		var prefix="p%d_"%(shot-4) if shot in [4,5,6,7] else ""
		print("TAKE ",shot," ",a,"-",b," ",g.result_title)
		for frame in range(a,b):
			if (frame-a)%stride and frame!=b-1:continue
			var time=frame/60.0
			var name=dest+"/%s%04d.jpg"%[prefix,frame]
			compose(shot,time)
			await RenderingServer.frame_post_draw
			var im=vp.get_texture().get_image()
			if preview:im.save_jpg(name,.95)
			else:im.save_jpg(name,.992)
			did+=1
			if did%100==0:print("Frames ",did,"  ",Time.get_ticks_msec()-output_t0,"ms")
	print("EXPOSED ",did," frames in ",Time.get_ticks_msec()-output_t0,"ms")
	vp.queue_free()
	await process_frame
	quit()

func hole(index:int,golfer:int):
	g.players[0].golfer=golfer
	g.round_position=0;g.round_holes[0]=index-1;g.hole_index=index-1
	g.players[0].breakfast_used=false
	g.start_hole()
	g.breakfast_flash=0.0
	pin=g.course.pin
	cup=pin-Vector3.UP*.1
	# The original cup is an elevated marker. Lay it flush for macro photography.
	for obj in g.course.get_children():
		if not obj is MeshInstance3D or not obj.mesh is CylinderMesh:continue
		if obj.position.distance_to(pin+Vector3.UP*.08)<.001:
			obj.position=cup-Vector3.UP*.019
			obj.rotation=Vector3(-.018,0,.026)
			obj.mesh.radial_segments=96
			obj.material_override=ShaderMaterial.new()
			obj.material_override.shader=load("res://marketing/trailer/production/cup.gdshader")
			obj.scale=Vector3(.72,1,.72)
		elif obj.position.distance_to(pin+Vector3.UP*2.2)<.001:
			obj.position-=Vector3.UP*.10
			obj.scale=Vector3(.72,1,.72)

func play(c:int,p:float,angle:float=0,style:int=0):
	g.club=c;g.shot_style=style;g.aim+=deg_to_rad(angle)
	g._update_marker()
	g.shoot(p)
	path=[g.ball.position]
	while g.state=="flight" and path.size()<980:
		g._physics_process(1.0/60.0)
		path.append(g.ball.position)
	print("Shot ",c," ",p," ",path.size()-1," ",g.result_title," pin ",pin," start ",path[0]," end ",path[-1])

func prepare(shot:int):
	for ob in fx:ob.queue_free()
	fx.clear()
	g.hud.hide()
	g.trajectory.hide();g.marker.hide()
	g.ball.scale=Vector3.ONE
	g.ball.rotation=Vector3.ZERO
	sun.directional_shadow_max_distance=105 if shot in [0,1,9] else 250
	if shot in [0,1,9]:
		hole(12,0)
		play(7,.80,1.55)
		if shot==0:make_spray()
		if shot in [1,9]:
			g.take_breakfast_ball()
			play(7,.86,1.55)
		if shot==9:
			g.advance_turn()
			play(13,.59,4.0)
	elif shot==2:hole(15,3)
	elif shot==3:
		hole(13,2);play(0,1.0)
		g._update_camera(0,true)
	elif shot in [4,5,6,7]:
		hole([6,13,16,10][shot-4],[1,6,3,7][shot-4])
		play(g.club,1.0)
	elif shot==8:
		hole(16,4);play(7,.99,4.7);g.advance_turn();play(12,.515,.9,1)
	elif shot==10:hole(16,0)
	g.golfer.visible=not shot in [2,10]
	g.ball.visible=g.golfer.visible
	g.state="flight"
	g.keyboard_charge=false

func pos(at:float)->Vector3:
	at=clampf(at,0,path.size()-1)
	return path[floori(at)].lerp(path[ceili(at)],fposmod(at,1.0))

func animate(at:float):
	g.swing_elapsed=at/60.0
	g.impact_pending=at<51
	g._animate_stroke(maxf(0,g.swing_elapsed))
	g.ball.position=pos(at)
	g.ball_pos=g.ball.position+Vector3.UP*.145
	g.ball.rotation.x=-maxf(0,at-51)*.32

func camera(from:Vector3,to:Vector3,fov:float,blur=0.0,subject=null,bank=0.0):
	cam.position=from;cam.look_at(to,Vector3.UP);cam.rotate_object_local(Vector3.BACK,deg_to_rad(bank))
	cam.fov=fov
	focus=to if subject==null else subject
	lens.set_shader_parameter("focal",(focus-from).dot(-cam.global_basis.z))
	lens.set_shader_parameter("blur_strength",blur)
	lens.set_shader_parameter("glow",.80 if blur>0 else .35)

func talent(from:Vector3,to:Vector3,fov:float,blur=3.4,bank=0.0):
	camera(g.golfer.to_global(from),g.golfer.to_global(to),fov,blur,null,bank)

func compose(shot:int,t:float):
	g.ball.visible=not shot in [2,10]
	g.golfer.visible=g.ball.visible
	g.ball.scale=Vector3.ONE
	var u:float
	match shot:
		0:
			animate(minf(322,(t-1.5)*60+50))
			if t<.6:
				u=t/.6
				var d=path[0]
				camera(d+Vector3(.46-.18*u,.123-.044*u,-.09-.14*u),d+Vector3(.003,-.016,.031-.028*u),34-1*u,4.8,d)
			elif t<2.0:
				u=(t-.6)/1.4
				talent(Vector3(1.8-1.45*u,.82+.43*u,-4.44+.15*u),Vector3(0,1.17,-.42),42,3,-3+3*u)
			elif t<3.6:
				u=(t-2.0)/1.6
				var at=80+211*u
				animate(at)
				chase(at,Vector3(.88*cos(u*2.9),.36,1.72),1.0,48,6.0*sin(u*5.6))
			else:
				u=t-4
				animate(minf(322,323+u*20))
				if u>=0:g.ball.hide()
				else:g.ball.scale=Vector3.ONE*1.25
				camera(splash_at+Vector3(3.5-.6*u,1.5-.25*u,2.3),splash_at+Vector3(0,.67,0),35,2.7,splash_at)
				spray(u)
		1:
			var at=(t-6)*60+50
			animate(at)
			if t<6.65:
				u=(t-5.4)/1.25
				talent(Vector3(3.8-.68*u,.54+u*.56,-2.61-.83*u),Vector3(-.15,1.1,-.55),41,2.8,3-4*u)
			elif t<8.5:
				u=(t-6.65)/1.85
				at=89+219*u
				animate(at)
				chase(at,Vector3(-.92+1.41*u,.22+u*.34,1.48+1.6*u),1.0,50,-6+10*u)
			else:
				u=(t-8.5)/1.5
				at=307+175*u
				animate(at)
				var b:Vector3=g.ball.position
				camera(Vector3(6-2.1*u,-.8-1.06*u,-142.8+3*u),Vector3(0,-1.1-1.28*u,-131.0-5*u),34,1.4,b)
				g.ball.scale=Vector3.ONE*1.35
		2:
			u=(t-10)/2.0
			camera(pin+Vector3(32-36*u,39-11*u,66-19*u),pin+Vector3(0,1,6),51,0,null,-4+6*u)
		3:
			var at=(t-18)*60+50
			animate(at)
			if t<19.75:
				g.hud.show();g.hud.queue_redraw();g.trajectory.show()
				g.state="aim" if at<0 else "flight"
				g.keyboard_charge=at<0
				g.charge=clampf(1.0+at/109.0,0,1)
				g.swing_clock=g.charge/.55
				g.shot_distance=(path[0] as Vector3).distance_to(g.ball.position)/.9144
				g.shot_time=maxf(0,(at-50)/60)
				g.shot_carry=g.shot_distance
				g.shot_roll=0;g.shot_landed=false
				g.in_air=at>50
				g.trail.clear()
				for i in range(50,floori(at),2):g.trail.append(path[i])
				g._draw_trail()
				cam.fov=58
				g._update_camera(stride/60.0,at<0)
				lens.set_shader_parameter("blur_strength",0.)
				lens.set_shader_parameter("glow",.28)
			else:
				g.hud.hide();g.trajectory.hide()
				u=(t-19.75)/1.75
				at=155+255*u
				animate(at)
				chase(at,Vector3(-2+3*u,.62+u,2.1+2.3*u),1.22,50,8-10*u)
		4,5,6,7:
			u=(t-21.5)/3
			var at=(t-22.4-(shot-4)*.44)*45+50
			animate(at)
			talent(Vector3(1.05-.8*u,1.3-.42*u,-3.75-.5*u),Vector3(0,1.34,-.38),52,3)
		8:
			u=t-25.5
			var at=50+60*u
			animate(minf(at,154))
			if t<26:
				talent(Vector3(1.6-.84*u,1.26-.2*u,-4.0-.3*u),Vector3(-.3,1.12,-.56),44,2.35,2)
			else:
				u=(t-26)/1.5
				at=80+97*u
				animate(minf(154,at))
				var b:Vector3=g.ball.position
				camera(Vector3(10.4-12*u,1.7-3.1*u,pin.z+6.4-2*u),b.lerp(cup,.12+.32*u),42-14*u,2,b)
				if at>=155:g.ball.hide()
		9:putt(t)
		10:
			u=(t-34)/6.0
			camera(pin+Vector3(-22+19*u,19-11*u,67-34*u),pin+Vector3(0,6,0),44,0,null,0)

func chase(at:float,offset:Vector3,scale_by:float,angle:float,bank:float):
	var b=pos(at)
	var travel=(pos(at+1)-pos(at-1)).normalized()
	var side=travel.cross(Vector3.UP).normalized()
	var top=side.cross(travel)
	var from=b+side*offset.x+top*offset.y-travel*offset.z
	camera(from,b+top*.11,angle,1.25,b,bank)
	g.ball.scale=Vector3.ONE*scale_by

func putt(t:float):
	var at=50+(t-30)*60
	if t>=30:
		at=50+(t-30)*45
	animate(minf(at,179))
	var u:float
	if t<29:
		u=(t-27.5)/1.5
		talent(Vector3(1-.45*u,1.74,-2.14+.52*u),Vector3(-.285+.080*u,1.87,-.49),29,4.2,-3+3*u)
	elif t<30.55:
		u=(t-29)/1.55
		talent(Vector3(1.72-1*u,.7-.28*u,-3.81-.11*u),Vector3(-.50,1.08,-.5),41,3.2)
	else:
		var b:Vector3=g.ball.position
		if at>179:
			u=clampf((at-179)/29.,0,1)
			var off=(path[179]-cup-Vector3.UP*.075)
			b=cup+Vector3.UP*.075+off*(1.0-u*.992)
			if u>.78:b.y-=.23*pow((u-.78)/.22,2.0)
			if u>=1:g.ball.hide()
			g.ball.position=b
		g.ball.rotation.x=-(path[0] as Vector3).distance_to(b)/.075
		if t<31.8:
			u=(t-30.55)/1.25
			camera(b+Vector3(.96-.21*u,.19,-.46+.94*u),b+Vector3(0,.01,-.086),28-4*u,4.2,b)
		else:
			u=(t-31.8)/2.2
			camera(cup+Vector3(1.92-1.28*u,1.13-.70*u,-1.66+1.33*u),cup+Vector3(0,.03,.50*(1-u)),31+7*u,3,b)

func make_spray():
	var rng=RandomNumberGenerator.new()
	rng.seed=1108
	for i in range(178):
		var ob:MeshInstance3D
		if i<174:
			ob=g.course.sphere(splash_at,.01,Color("efffff") if i%3==0 else Color("9ddae3"),g)
			ob.set_meta("v",Vector3(rng.randf_range(-1.9,1.9),rng.randf_range(1.1,5.65),rng.randf_range(-2.6,1.3)))
			ob.set_meta("r",rng.randf_range(.55,2.55))
			ob.set_meta("lag",.002*(i%55))
		else:
			ob=MeshInstance3D.new();ob.mesh=TorusMesh.new()
			ob.mesh.inner_radius=.979;ob.mesh.outer_radius=1.0
			ob.material_override=StandardMaterial3D.new()
			ob.material_override.albedo_color=Color("9fd1ce")
			ob.set_meta("lag",(i-174)*.102)
			g.add_child(ob)
		ob.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ob.hide();fx.append(ob)

func spray(u:float):
	for ob in fx:
		var age=u-float(ob.get_meta("lag"))
		ob.visible=age>0
		if not ob.visible:continue
		if ob.has_meta("v"):
			var v:Vector3=ob.get_meta("v")
			ob.position=splash_at+v*age-Vector3.UP*(6.9*age*age)
			ob.visible=ob.position.y>splash_at.y
			ob.scale=Vector3(1,1.+1.9*exp(-age*6),1)*ob.get_meta("r")*(1.5-age*1.8)
		else:
			ob.position=splash_at+Vector3.UP*.007
			ob.scale=Vector3(.02+2.2*age,.42,.02+2.2*age)
