####################################################################
class DRay extends DBaseTrap
####################################################################
/* This script will create one or multiple SFX effects between two objects and scale it up accordingly. The effect is something you have to design before hand.
	ParticleBeam(-3445) is a good template. Two notes before, on the archetype the Particle Group is not active and uses a T1 only bitmap.
NOTE: This script uses only the SFX->'Particle Launch Information therefore the X value in gravity vector in 'Particle' should be 0.

Following parameters are used:
DRayFrom, DRayTo	These define the start/end objects of the SFX. If the parameter is not used the script object is used)
DRaySFX				Which SFX object should be used. Can be concrete.

DRayScaling	0 or 1	0 (Default) will increase the bounding box where the particles start. 
					1 will increase their lifetime use this option if you want it to behave more like a "shooter".



DRayAttach	(not implemented) will attach one end of the ray to the from object via detail attachment. By sending alternating TurnOn/Off Updates you can link two none symetrical moving objects together.
					
Each parameter can target multiple objects also more than one special effect can be used at the same time.
####################################################################*/
{
	function GetRayEnds(param, DN)
	{
	/* T-265: object ids, so a name compares equal to LinkDest. Unknown names are dropped - 0 matches every link. */
		local ids = []
		foreach (obj in DGetParam(_script + param, self, DN, kReturnArray))
		{
			if (obj == null || obj == "")					// [null], empty value: StringToObjID would throw on str[0]
				continue
			local id = ::DScript.StringToObjID(obj)
			if (id)
				ids.append(id)
			else if (::IsEditor())							// may repeat with DRayRepeat
				DPrint("WARNING: " + _script + param + ": no object '" + obj + "', skipped.", kDoPrint, ePrintTo.kMonolog)
		}
		return ids
	}

	function DoOn(DN)
	{
		local fromset = GetRayEnds("From", DN)
		local toset   = GetRayEnds("To", DN)
		local type    = DGetParam(_script + "Scaling",0 , DN)
		local attach  = DGetParam(_script + "Attach", false, DN)
		foreach (sfx in DGetParam(_script + "SFX","ParticleBeam",DN,kReturnArray))
		{
			local vel_max 	= ::Property.Get(sfx,"PGLaunchInfo","Velocity Max").x
			local time_max 	= ::Property.Get(sfx,"PGLaunchInfo","Max time")
			local box_min 	= ::Property.Get(sfx,"PGLaunchInfo","Box Min")
			local box_max 	= ::Property.Get(sfx,"PGLaunchInfo","Box Max")
			foreach (from in fromset)
			{
				local vfrom = ::Object.Position(from)
				foreach (to in toset)
				{
					if (to == from)														// SKIP if to an from object is the same.
						continue
					local vto 		= ::Object.Position(to)
					local vconnect 	= vto - vfrom
					local d 		= vconnect.Length()
					//Bounding Box and Area of Effect
					local sfxobj 	= null
					// possible TODO: Particles Start launched. Makes the effect more solid but doesn't hit the From object as precise, the box is slightly bigger. How much? extra * 2?
						
					//Checking if a SFX is already present or if it should be updated.
					foreach (link in ::Link.GetAll("ScriptParams", from)){				// This is slow.
						if (LinkDest(link) == to){
							local raw = ::LinkTools.LinkGetData(link, "")
							if (typeof raw != "string")						// unrelated ScriptParams link
								continue
							local data = split(raw, "+")	//See below. SFX Type and created SFX ObjID is saved
							if (data.len() == 3 && data[0] == "DRay" && data[1] == sfx.tostring()){
								sfxobj = data[2].tointeger()
								break
							}
						}
					}
					
					//Else Create a new SFX
					if (!sfxobj){
						sfxobj = ::Object.Create(sfx)
						//Save SFX Type and created SFX ObjID inside the Link.
						::LinkTools.LinkSetData(::Link.Create("ScriptParams",from,to),null,"DRay+"+sfx+"+"+sfxobj)	
					}

					//Here the fancy stuff: Adjust SFX size to distance.
					local h = ::vector(vconnect.x,vconnect.y,0).GetNormalized()		//Normalization of the projected connecting vector
					local facing = null
					local pos = vfrom					// where the effect object goes
					if (type != 0)	//Scaling Type 1: Increases the lifetime of the particles. Looks more like a shooter.
					{
						//Only change if distance changed.
						if (::Property.Get(sfxobj,"PGLaunchInfo","Max time") != d / vel_max){	// T-279: the effect's, not the template's
							::Property.Set(sfxobj,"PGLaunchInfo", "Min time", d / vel_max)
							::Property.Set(sfxobj,"PGLaunchInfo", "Max time", d / vel_max)
						}
						//Gets the new facing vector. Trignometry is cool! 
						if (h.y < 0)
							facing = ::vector(0, asin( vconnect.z / d) / kDegToRad + 180, acos(-h.x) / kDegToRad)
						else
							facing = ::vector(0, asin(-vconnect.z / d) / kDegToRad, acos(h.x) / kDegToRad)
					}
					else	//Scaling Type 0 (Default): Increases the Bounding box and the amount of particles, instead. 
					{
						//new length
						local extra = vel_max * time_max	//Particles can start at the side and drift outwards of it by this extra distance.
						local newb = (d - extra)/ 2	//Distance from the center, therefore half the size of the area the particles can actually appear.
						pos = vfrom + vconnect / 2	//Box center coordinates. T-266: per target, also when the size is unchanged.

						// Only update box size when, the size changes.
						if (::Property.Get(sfxobj,"PGLaunchInfo","Box Max").x != newb){	// T-279: the effect's box, not the template's
							box_max.x =  newb
							box_min.x = -newb
							::Property.Set(sfxobj, "PGLaunchInfo", "Box Max", box_max)
							::Property.Set(sfxobj, "PGLaunchInfo", "Box Min", box_min)
								
							//Scale up the amount of needed particles
							local n = vel_max*time_max + abs(box_min.x) + box_max.x //Absolute length of the area the particles can appear
							/*important TODO: Think about it
							local n = extra+(2*newb)
							but => extra + d - etra=d , then next line is useless d/d=1. Mistake not checking the old values?
							FIX: Need to grab the values from sfx into n and compare to the ones from sfxobj saved in d.
							*/
							::Property.Set(sfxobj,"ParticleGroup","number of particles",(d/n * Property.Get(sfx,"ParticleGroup","number of particles").tointeger()))
						}
						
						if (h.y < 0)
							facing = ::vector(0,asin(vconnect.z / d) / kDegToRad, acos(-h.x)/ kDegToRad)
						else
							facing = ::vector(0,asin(vconnect.z / d) / kDegToRad, acos(h.x) / kDegToRad + 180)
					}
					
					//low priority TODO if (attach), just another way of doing it.
						// {
						// local link = Link.Create("DetailAttachement",sfxobj,from)
						//LinkTools.LinkSetData(link, "rel rot", vector(facing.z-Object.Facing(from).z,facing.y-Object.Facing(from).y,0))
						//LinkTools.LinkSetData(link, "rel pos", vfrom)
						// }
					// else
					
					//Move the object to it's new position and rotate it to match the new alignment.
					Object.Teleport(sfxobj,pos,facing)
				}
			}
		}	
	}

	function DoOff(DN)
	{
		foreach (from in GetRayEnds("From", DN))
		{
			foreach (link in ::Link.GetAll("ScriptParams", from))
			{
				local raw = ::LinkTools.LinkGetData(link, "")
				if (typeof raw != "string")					// unrelated ScriptParams link
					continue
				local data = split(raw,"+")
				if (data.len() == 3 && data[0] == "DRay"){
					//DEBUG print("destroy:  "+data[2]+"   "+Object.Destroy(data[2].tointeger()))
					::Object.Destroy(data[2].tointeger())		// the effect object itself used to leak (its destroy sat inside a comment)
					::Link.Destroy(link)
				}
			}
		}
	}

}

####################################################################
class DArmAttachment extends DBaseTrap
####################################################################
/*
Attaches another object to the players arm.

So when using an empty hand model you can create your own custom weapons. It can be given to any weapon-ready object together with Inventory-> Limb Object: emptyhan or BJACHAND (Both Models included, made by Jason Otto and Soul Tear).
OR you can also add it to normal weapons to attach a Shield or Light or whatever creative stuff you come up with

Parameters:
DArmAttachmentUseObject:
= 0 (Default): Will create a dummy object and give it the Shape->Model: DArmAttachmentModel
= 1 Will create a copy of a real object/archetype specified in DArmAttachmentModel. If you want to attach special effects for example.
= 2 (experimental and not really working): Same as 1 but the object will be really physical -> Real collision sounds based on the object.
= 3 (experimental little working): Same as 2 but works even better. Disadvantage: Errors in DromEd, Model will pass through walls/objects.

DArmAttachmentModel: model name(0) or object Archetype (1) depending on (DArmAttachmentUseObject)
DArmAttachmentRot and DArmAttachmentPos: The model will most likely need some adjustments in position and Rotation. Both parameters take 3 arguments separated by , like this: "90,0,0" or "0.1,-0.6,-0.43". They stand for HPB Roation respectively xyz translation. But most like don't behave like you expect it. Best method how to figure out the numbers is to use it in combination with set game_mode_backup 0 (NEVER SAVE AFTER!) and modify the DetailAttachment Link. It's trial and error.

NOTE: You will also need to do some Hierarchy changes to adjust the sound and motions. Also I would say this script is not 100% finished please give feedback.
TIP: Remember you can use multiple different melee weapons by using the cycle command. Or design them so that you can also use them from the normal inventory.
####################################################################*/
{
DefOn = "InvSelect"

#	|-- On / Off--|
	function DoOn(DN){
		SetOneShotTimer("Equip",0.5)	// Need a little delay here as the arm object is not instantly created at InvSelect.
	}

#	|-- Handlers --|
	function OnTimer()
	{
		if (message().name == "Equip"){ 
			if (IsDataSet("DArmDummy"))					// one dummy was leaked per InvSelect
				::Object.Destroy(ClearData("DArmDummy"))
			local DN		= userparams()
			local sfxdummy 	= null
			local userealobj= DGetParam(_script+"UseObject", FALSE, DN)
			local model 	= DGetParam(_script+"Model", self, DN)

			// print("m1 = "+model)
			if (model == self && !userealobj)
				model = ::Property.Get(self,"ModelName")

			if (userealobj){
				sfxdummy = ::Object.BeginCreate(model)		// Changed
				::Property.SetSimple(sfxdummy,"RenderType",0)
			} else {
				sfxdummy = ::Object.BeginCreate(-1)
				::Property.Add(sfxdummy,"ModelName")
				::Property.SetSimple(sfxdummy,"ModelName",model)
				DPrint("Model is: " + ::Property.Get(sfxdummy,"ModelName"))
			}

			if (userealobj < 2)
				Physics.DeregisterModel(sfxdummy)
			//if (userealobj != 3)								// TODO
				Property.SetSimple(sfxdummy,"HasRefs",FALSE)
			//Weapon.Equip(self)
			local v_relrot  = DGetParam(_script + "Rot",null,DN)
			if (typeof v_relrot == "string"){					// Compatibility with old version
				v_relrot  = ::split(v_relrot,",")					
				v_relrot  = ::vector(v_relrot[0].tofloat() , v_relrot[1].tofloat(),  v_relrot[2].tofloat())
			}
			else if (typeof v_relrot != "vector")
				v_relrot = ::vector()
				
			local v_relpos  = DGetParam(_script + "Pos",null,DN)
			if (typeof v_relpos == "string"){
				v_relpos  = ::split(v_relpos,",")
				v_relpos  = ::vector(v_relpos[0].tofloat() , v_relpos[1].tofloat(),  v_relpos[2].tofloat())
			}
			else if (typeof v_relpos != "vector")
				v_relpos = ::vector(0.1,-0.6,-0.43)	


			local l = ::Link.Create("DetailAttachement", sfxdummy, Object.Named("PlyrArm"))
			::LinkTools.LinkSetData(l,"Type", 2)
			::LinkTools.LinkSetData(l,"joint",10)
			::LinkTools.LinkSetData(l,"rel pos",v_relpos)
			::LinkTools.LinkSetData(l,"rel rot",v_relrot)
			Object.EndCreate(sfxdummy)
			SetData("DArmDummy", sfxdummy)
		}
		
		if (RepeatForCopies(::callee()))		// T-32: pass callee, not the bound method.
			base.OnTimer()
	}
}



#########################################
class DObjectFaceTarget extends DBaseTrap
/* Rotates a set of objects to face a specific target.
{Offset} a facing correction <bank, pitch, heading> per {Viewer}, e.g. <0,0,-90> for a model whose front is +y.
{ExactRotation}=1 composes it in the object's own frame (rotation matrices) instead of adding the angles,
see FacingTo and docs/HUD_ROTATION.md. Default 0 keeps the old sum.
A plain number {Offset} is added to all three axes in both modes - the exact mode needs a vector. */
#########################################
{
	function ResizeArrayToArray( ar1, ar2, fill){
		if (ar1.len() == ar2.len())
			return
		if (ar1.len() == 1)
			ar1.resize(ar2.len(), ar1[0])
		else if (ar1.len() < ar2.len()){	// if more offsets than viewers no worry.
			ar1.resize(ar2.len(), fill)
		}
	}

	function FacingTo(obj, to, correction = 0, exact = false, mA = null, mB = null){
		// Basic: Euler sum - exact for a bank or pitch correction, but a heading correction turns around the
		// world vertical, so a model whose front is not +x stays level when the target is above/below it.
		// exact ({ExactRotation}=1): the correction acts in the object's own frame - R(face) * R(correction).
		// correction may be a precomputed matrix (array) - DObjectPanTo caches it; mA/mB = scratch to reuse.
		local face = ::DScript.RelativeAngles(obj, to)
		if (exact){
			if (typeof correction == "vector")
				correction = ::DHudObject.AnglesToMatrix(correction)
			if (typeof correction == "array")
				return ::DHudObject.MatrixToAngles(::DHudObject.MatMul(::DHudObject.AnglesToMatrix(face, mA), correction, mB))
		}
		return face + correction
	}

	function ObjectFaceTarget(obj, to, correction = 0, exact = false){	// correction is a vector
		::DScript.SetFacingForced(obj, FacingTo(obj, to, correction, exact))
	}

	function DoOn(DN)
	{
		local target	= DGetParam(_script+"Target", self, DN)
		local offset	= DGetParam(_script+"Offset",    0, DN, kReturnArray)
		local Viewers	= DGetParam(_script+"Viewer", self, DN, kReturnArray)
		
		local exact		= DGetParam(_script+"ExactRotation", FALSE, DN)

		ResizeArrayToArray(offset, Viewers, 0)	// each object can has it's own offset.
		foreach (i, obj in Viewers){
			ObjectFaceTarget(obj, target, offset[i], exact)
		}
	}
}

#########################################
class DObjectPanTo extends DTrigger
#########################################
{
/* In effect similar to DObjectFaceTarget but gradually over time. */
	target		= null
	offset		= null
	speed		= null
	Viewers	 	= null
	exact		= null	// {ExactRotation}, read in DoOn. Then offset holds R(Offset) matrices.
	mA			= null	// exact mode scratch matrices, per instance
	mB			= null
	// T-49 fixed: UpdateAll() collects finished viewers and removes them after the iteration.
	
	function PanToTarget(obj, target, speed, correction){
		local full_change = ::DObjectFaceTarget.FacingTo(obj, target, correction, exact, mA, mB)
			//full_change.z += 180
		local facing = Object.Facing(obj)
		// Fix for 0° <-> 360° gap
		if (::abs(full_change.x - facing.x) > 180)
			facing.x -= 360
		if (::abs(full_change.z - facing.z) > 180)
			full_change.z += 360
		if (::abs(full_change.y - facing.y) > 180)
			full_change.y += 360
		local difference  = (full_change - facing)
		
		/* if (false){					#DEBUG POINT
			print(Object.Facing(obj))
			print(full_change)
			print(difference)
			print(difference.Length())
		} */														// This won't hurt even if it fails.

		if ((difference).Length() < speed){
			::DScript.SetFacingForced(obj, full_change)				// Fix to end point.
			// Extra relay messages
			if (_script + "TSingleOff" in userparams()){
				SourceObj = obj										// [source] will be this object.
				TriggerMessages("SingleOff", userparams(), obj)
			}
			// Auto Remove item from queue?
			if (DGetParam(_script + "AutoOff", true))
				return "remove"			// T-49: the caller drops it after its loop - removing here skipped the next viewer and desynced offset.
			return true
		}
		difference.Normalize()
		// (difference) normalized to 1 degree * speed in degrees per frame + current facing.
		::DScript.SetFacingForced(obj, difference * speed + facing)
	}

	function UpdateAll(){
		// T-49: collect finished viewers, remove after the loop. Parallel offset array stays in sync.
		local finished = []
		foreach (i, viewer in Viewers){
			if (PanToTarget(viewer, target, speed, offset[i]) == "remove")
				finished.append(i)
		}
		local last = null
		for (local j = finished.len() - 1; j >= 0; j--){
			last = Viewers[finished[j]]
			Viewers.remove(finished[j])
			offset.remove(finished[j])
		}
		if (last != null && Viewers.len() == 0){
			// Sent message?
			if (_script + "TOff" in userparams()){
				SourceObj = last						// message that finished it's facing queue.
				TriggerMessages("Off", userparams(), last)
			}
			DoOff()										// LastObj, no last timer
		}
	}

#	|-- Message Handlers --|
	function FrameUpdate(script = null){
		if (script != null && TOwner(script, "T") != null)	// T-212/T-211: a T per-frame repeat relays - this pan step hides DTrigger's FrameUpdate
			return base.FrameUpdate(script)
		if (!target){						// on Reload.
			if (typeof GetData("Active") != "string")
				ClearData("Active")			// float-interval mode: members died with the reload - let DoOn arm a fresh timer chain.
			return DoOn(userparams())
		}	
		UpdateAll()
		return true
	}

	function OnTimer(){
		if (message().name == "DFaceUpdate"){
			if (FrameUpdate() && IsDataSet("Active")){			// false on reload->!target->DoOn() was called and new timer started there.
				SetData("Active", SetOneShotTimer("DFaceUpdate", message().data, message().data))
			}
		}
		base.OnTimer()
	}
	
	function OnBeginScript(){
		// Reregister
		local data = GetData("Active")
		if (data && (typeof data) == "string"){
			::DHandler.PerFrame_ReRegister(this, DGetParam(_script + "Interval",  2))
		}	
		base.OnBeginScript()
	}
	
#	|-- On Off --|
	function DoOn(DN){
		target	= DGetParam(_script + "Target", self, DN)
		offset	= DGetParam(_script + "Offset",    0, DN, kReturnArray)
		speed	= DGetParam(_script + "Speed",     3, DN) // degrees per frame
		Viewers = DGetParam(_script + "Viewer", self, DN, kReturnArray)
		exact	= DGetParam(_script + "ExactRotation", FALSE, DN)

		::DObjectFaceTarget.ResizeArrayToArray(offset, Viewers, 0)
		if (exact){											// R(Offset) is constant: build it once, not per update.
			foreach (i, o in offset)
				if (typeof o == "vector")
					offset[i] = ::DHudObject.AnglesToMatrix(o)
			mA = ::array(9)
			mB = ::array(9)
		}
		UpdateAll()
		if (!Viewers || !Viewers.len())						// T-114: everyone already faced the target, so UpdateAll() called
			return											// DoOff(), which nulls Viewers - .len() on null threw here.
		if (!IsDataSet("Active")){
			local interval = DGetParam(_script + "Interval",  2, DN)
			if (!interval)	// Can be 0.
				return
			if (typeof interval == "integer"){	// Per Frame or float?
				SetData("Active",
					::DHandler.PerFrame_Register(this, interval))
			} else {
				SetData("Active", 
					SetOneShotTimer("DFaceUpdate", interval, interval))	// store the delay in the data slot.
			}
		}
	}
	
	function DoOff(DN = null){
		DPrint("All done.")
		if (typeof GetData("Active") == "string"){
			::DHandler.PerFrame_DeRegister(this)
			ClearData("Active")
		}
		else
			KillTimer(ClearData("Active"))
		// clear variables
		Viewers = null
		target  = null
		offset  = null
		speed	= null
	}

}

#########################################
class DHudObject extends DBaseTrap
/* Creates the frobbed item and keeps it in front of the camera. (So actually not limited to the compass.)
Its orientation stays fixed in your view: it follows the camera's pitch and bank, the player object
carries the heading. DHudCompass instead keeps a fixed world heading (its right points north).
A good down scale for the compass is 0.25.

{Rotation}	 offset <bank, pitch, heading> in degrees. A plain number is a pitch.
{Spin}		 <bank, pitch, heading> degrees added per frame, a vector.
{ExactRotation}
	= 0 (default) basic: the original Euler arithmetic - camera <bank, pitch, 0> + {Rotation} + {Spin},
		component by component. Cheap, but only exact while {Rotation}/{Spin} use the bank axis alone,
		or the pitch axis alone while not leaning. A heading part turns around the player's vertical
		axis instead of the object's own one, so it goes wrong as soon as you look up or down.
	= 1 exact: the same rotations composed as rotation matrices, so {Rotation} and {Spin} always act in
		the object's own frame. About 2-3x the per-frame cost of basic (a few us), see docs/HUD_ROTATION.md.
		"Exact" holds under the assumption that the link parent (the player object) carries the heading
		only. Whether the camera bank (leaning) belongs in the formula is unverified in DromEd (T-162).

Alternatively DHudModel can be used with the main differences:
DHudCompass will use the selected inventory item, with DHudModelObject another object can be chosen.
DHudModel is independent of the scaleing of the original object.*/
#########################################
{
DefOn		= "FrobInvEnd"
DefOff		= null
loc_offset	= vector()
rot_offset	= null
rot_matrix	= null	// ExactRotation: R(rot_offset), built once in DoOn. null = basic mode.
mA			= null	// ExactRotation scratch matrices, per instance (made in DoOn) - no per-frame allocation.
mB			= null
AttachLink 	= null // Faster to store it in the instance instead of getting the data twice per frame.
SpinBase 	= null
spin	 	= null
pos_vector	= vector()

	/* |-- Rotation math --|
	Euler triples (x=bank, y=pitch, z=heading) only add up correctly while a single axis is
	involved. Basic mode adds them anyway (cheap); ExactRotation composes matrices instead.
	Convention: R = Rz(heading)*Ry(pitch)*Rx(bank), column vectors, +x forward, positive pitch
	looks down - the same as DScript.RelativeAngles. "rel rot" is taken as child = parent * R(rel)
	with the player object (heading only) as parent, the frame the rel pos math below uses too.
	Not yet confirmed in DromEd - A/B recipe in docs/HUD_ROTATION.md.
	Matrices are flat row-major arrays, m[3*row + col]. Optional `m` = storage to reuse.	*/
	function AnglesToMatrix(a, m = null){
		local sx = ::sin(a.x * kDegToRad), cx = ::cos(a.x * kDegToRad)	// bank
		local sy = ::sin(a.y * kDegToRad), cy = ::cos(a.y * kDegToRad)	// pitch
		local sz = ::sin(a.z * kDegToRad), cz = ::cos(a.z * kDegToRad)	// heading
		if (!m) m = ::array(9)
		m[0] = cz*cy;	m[1] = cz*sy*sx - sz*cx;	m[2] = cz*sy*cx + sz*sx
		m[3] = sz*cy;	m[4] = sz*sy*sx + cz*cx;	m[5] = sz*sy*cx - cz*sx
		m[6] = -sy;		m[7] = cy*sx;				m[8] = cy*cx
		return m
	}

	function MatMul(a, b, m = null){		// a * b. m may be a (rows are read before written), never b.
		if (!m) m = ::array(9)
		for (local i = 0; i < 9; i += 3){
			local a0 = a[i], a1 = a[i+1], a2 = a[i+2]
			m[i]   = a0*b[0] + a1*b[3] + a2*b[6]
			m[i+1] = a0*b[1] + a1*b[4] + a2*b[7]
			m[i+2] = a0*b[2] + a1*b[5] + a2*b[8]
		}
		return m
	}

	function MatMulT(a, b, m = null){		// transpose(a) * b - the transpose is the inverse rotation. m is neither a nor b.
		if (!m) m = ::array(9)
		for (local i = 0; i < 3; i++){
			local a0 = a[i], a1 = a[i+3], a2 = a[i+6]
			m[3*i]   = a0*b[0] + a1*b[3] + a2*b[6]
			m[3*i+1] = a0*b[1] + a1*b[4] + a2*b[7]
			m[3*i+2] = a0*b[2] + a1*b[5] + a2*b[8]
		}
		return m
	}

	function MatrixToAngles(m){
		// Inverse of AnglesToMatrix: pitch in [-90, 90], bank and heading in [-180, 180].
		// Gimbal lock (pitch within ~0.08 deg of +-90): bank is folded into heading.
		if (m[6] <= -0.999999 || m[6] >= 0.999999)
			return ::vector(0, (m[6] < 0)? 90 : -90, ::atan2(-m[1], m[4]) / kDegToRad)
		return ::vector(::atan2(m[7], m[8]) / kDegToRad,		// bank
						::asin(-m[6]) / kDegToRad,				// pitch
						::atan2(m[3], m[0]) / kDegToRad)		// heading
	}

	function NextSpin(){					// spin angle for this frame, then advance.
		local s = spin
		if (++spin >= 360)
			spin = 0
		return s
	}

	function GetRotation(){
		return rot_matrix ? ExactRotation() : BasicRotation()
	}

	function BasicRotation(){
		// The original arithmetic. Camera <bank, pitch, 0> is exact on its own: the player object
		// (the parent) already carries the heading. Adding {Rotation}/{Spin} on top is the inexact part.
		local v = Camera.GetFacing()
		v.z = 0
		if (SpinBase)
			v += SpinBase * NextSpin()
		return v + rot_offset
	}

	function ExactRotation(){
		// rel = R(bank, pitch, 0) * R(Rotation) * R(Spin): offset and spin in the object's own frame.
		// Adding the camera bank is right only if the parent does not bank - unverified (T-162, recipe D).
		local v = Camera.GetFacing()
		v.z = 0
		local m = MatMul(AnglesToMatrix(v, mA), rot_matrix, mB)
		if (SpinBase)
			MatMul(m, AnglesToMatrix(SpinBase * NextSpin(), mA), m)
		return MatrixToAngles(m)
	}


#	|-- Message Handlers --|
	function OnBeginScript()
	{	// Re set data after reload.
		if (IsDataSet("Active")){
			// rot_offset = vector()
			AttachLink = GetData("CompassLink"); 	// Restore data
			DoOn(userparams(), null, true)
			::DHandler.PerMidFrame_ReRegister(this);
		}
		base.OnBeginScript()
	}

	function OnCalcLocOffset(){
		local ScreenY = ::DHandler.OverlayHandlers.FrameUpdater.WidthToY
		if (!ScreenY)
			return 	PostMessage(self, "CalcLocOffset")	// If the Handler has not done the calculation yet. It needs 2 frames after DoOn.

		local ScreenZ = ::DHandler.OverlayHandlers.FrameUpdater.HeightToZ
	
		local pos = DGetParam(_script + "Position", null, userparams())
		if (!pos)
			pos = vector(0.6, 0, -70)	// Default, don't want to init this in DGetParam just to destroy it again.
		if (typeof(pos) != "vector")
			DPrint("ERROR: Position must be a vector: Use: {Position}= \"<x, y, z\", with y and z in % of screen.", kDoPrint, ePrintTo.kUI | ePrintTo.kMonolog)
		pos.y = pos.y /100 * ScreenY
		pos.z = pos.z /100 * ScreenZ	
	
		loc_offset = pos
	}

# |-- Frame update & Object Creation --|
	/* First will calculate the absolute targeted world position of the object.
		Then calculates the relativ vector between the player to that point.
		Lastly adjust it by the relativ camera offset.
		I think this might be doable with skipping WorldToObj and CalcRel to (0,0,0)
		
		Problem Camera.GetPosition and PLAYER_HEAD are not the same locations :/
	*/
	function FrameUpdate(script = null){
		LinkTools.LinkSetData(AttachLink, "rel rot", GetRotation())
		//local v 	= vector()
		//local rot	= vector()
		// Offset to camera. Camera.Position is not sufficient!
		// ::Object.CalcRelTransform(::PlayerID, ::PlayerID, DHudObject.pos_vector, vector(), 4, 0)					
		#NOTE This is now calculated on the DHandler before calling this function. More efficient for more than one HUD object.
		LinkTools.LinkSetData(AttachLink, "rel pos",
								Object.WorldToObject(::PlayerID, Camera.CameraToWorld(loc_offset)) + pos_vector)	// CameraToWorld nearly constant for all Copies.
	}

 	function CreateHudObj(ObjType, usedummy){
		local obj = null
		if (usedummy >= 0){								// Use Dummy or real
			if (usedummy){
				obj = Object.BeginCreate("Marker")
				::Property.SetSimple(obj, "ModelName", Property.Get(ObjType,"ModelName"))
				::Property.SetSimple(obj, "RenderType", 0)	// If marker is used need to make it visible again.
			} else
				obj = Object.BeginCreate(ObjType)		// Create Selected item
			Object.EndCreate(obj)
		} else
			obj = ObjType								// Use the object directly
		Physics.DeregisterModel(obj)					// We want no physical interaction with anything.
		local link = Link.Create("DetailAttachement", obj, ::PlayerID)
		LinkTools.LinkSetData(link,"Type", 3)			// Type: Submod
		LinkTools.LinkSetData(link,"vhot/sub #", 0) 	// Submod 0, the camera.

		// Save the CreatedObj and LinkID to update them in the timer function and destroy it in the DoOff
		SetData("Compass", obj)						
		AttachLink = SetData("CompassLink", link)
		return obj
	}

#	|-- DoOn Off --|
	function DoOn(DN, item = null, onreload = null){
	// Off or ON? Toggling item
		if (IsDataSet("Active") && !onreload)					// TODO: Make toggle optional
			{return DoOff(DN)}
		if (!rot_offset){									
			rot_offset = DGetParam(_script + "Rotation", vector(0,0,0), DN)
			if (typeof(rot_offset) != "vector")
				rot_offset = vector(0,rot_offset,0)
		}
		rot_matrix = null										// The mode is read here, once - not per frame.
		if (DGetParam(_script + "ExactRotation", FALSE, DN)){
			rot_matrix = AnglesToMatrix(rot_offset)				// constant: cached for the whole activation
			mA = ::array(9)
			mB = ::array(9)
		}
		SpinBase   = DGetParam(_script + "Spin", null, DN)
		if (SpinBase && typeof SpinBase != "vector")				// a number spins all three axes, as vector + number does in basic;
			SpinBase = ::vector(SpinBase)						// exact mode needs the vector to build a matrix from it.
		if (SpinBase)
			spin = 0
		PostMessage(self, "CalcLocOffset")						// Necessary info not available before next 1.1 frames
		if (onreload)
			return
		if (!item)												// base.DoOn from child.
			item = DGetParam(_script, (::GetDarkGame() != 1)? ::DarkUI.InvItem() : ::ShockGame.GetSelectedObj(), DN)
		item = CreateHudObj(item, DGetParam(_script+"UseDummy", TRUE))
		::DScript.ScaleToMaxSize(item, DGetParam(_script + "MaxSize", 0.20, DN))
		
		::DHandler.PerMidFrame_Register(this)
		SetData("Active")
		
		return item					// Return for base.DoOn on children.
	}

	function DoOff(DN){ 
		::DHandler.PerMidFrame_DeRegister(this)
		ClearData("Active")
		Object.Destroy(ClearData("Compass"))
		ClearData("CompassLink")
		return null
	}
}

#########################################
class DHudCompass extends DHudObject
/*#######################################
Like DHudObject it attaches the [DHudCompass]{Object}; by default the selected inventory item; to the camera at {Position} (default <0.6,0,-70).
Unlike DHudObject it cancels the camera heading: the object keeps a fixed world heading - with the
default {Rotation} <0,0,90 its right points north. A plain number {Rotation} is a heading. {Spin} turns the other way round.
{ExactRotation} as in DHudObject. Here basic and exact only differ while {Spin} is used or the camera banks (leaning):
without those, the camera heading is the outermost rotation and subtracting it is already exact.
Bank: basic also subtracts the camera bank (the original code); exact cancels the heading only, consistent with
DHudObject's heading-only parent. Which one is right while leaning is unverified in DromEd (T-162, recipe D).
NOTE (both modes, {Rotation} is applied heading-pitch-bank): Z-Rotation does not work intuitively in combination with pitch. Old advice:
imitate a Z 180° rotation via X,Y 180° Rotation.
*/
#######################################
{
	function BasicRotation(){
		// The original arithmetic: {Rotation} minus camera <bank, 0, heading> minus {Spin}.
		local v = Camera.GetFacing()
		v.y = 0
		if (SpinBase)
			v += SpinBase * NextSpin()
		return rot_offset - v
	}

	function ExactRotation(){
		// rel = Rz(heading)^T * R(Rotation) * R(-Spin). The parent (player object) is assumed to carry the
		// heading only, so only the heading is undone; the bank is left alone - unverified (T-162, recipe D).
		local v = Camera.GetFacing()
		v.x = 0
		v.y = 0
		local m = MatMulT(AnglesToMatrix(v, mA), rot_matrix, mB)
		if (SpinBase)
			MatMul(m, AnglesToMatrix(SpinBase * -NextSpin(), mA), m)
		return MatrixToAngles(m)
	}
#	|-- On	 Off --|
	function DoOn(DN, item = null, onreload = null){	// keep the base DoOn(DN, item, onreload) shape - the reload path calls with 3 args.
		rot_offset = DGetParam(_script + "Rotation", vector(0,0,90))
		if (typeof(rot_offset) != "vector")
			rot_offset = ::vector(0, 0, rot_offset)

		base.DoOn(DN, item, onreload)
	}
	
}

if (GetDarkGame() != 1){
// DInventoryMaster, DSubInventory, DInventoryDummy and DUseInventoryMaster are Thief only, SS has a nice management system.

#########################################
class DInventoryMaster extends DBaseTrap
#######################################
{
DefOn 			= "+InvSelect+FrobInvEnd+InvFocus"
DefOff 			= "InvDeSelect"
v_zero			= ::vector()			// as a few vectors are needed, lets ruse them instead of creating lots of instances frequently.
rot				= ::vector(0,0,90)
pos				= ::vector(1,0,0)
pos_offset 		= null
rot_offset 		= null
anchor_offset 	= null
anchor_rotation = null
	
	constructor(){
		base.constructor()
		if (GetClassName() == "DInventoryMaster")
			Object.SetName(self,"DInventoryMaster")
	}

	function OnBeginScript(){
		// Init the members BEFORE anything that can throw - a dead registration must not leave the offsets null.
		pos_offset 		= DGetParam(_script + "ItemPosition", v_zero)
		rot_offset 		= DGetParam(_script + "ItemRotation", v_zero)
		anchor_offset 	= DGetParam(_script + "AnchorPosition",::vector(0.3,0,0))
		anchor_rotation = DGetParam(_script + "AnchorRotation",v_zero)
		if (GetClassName() == "DInventoryMaster"){					// Not DSubInventory
			if (::DHandler){										// script construction order is arbitrary - the handler may not exist yet.
				::DHandler.RegisterExternHandler("DInventoryMaster", this)	// skips duplicates itself.
				//::getroottable()[GetClassName()] <- this					// this looks a bit dangerous but it's on a Squirrel level only.
			}
			else
				print("DScript FAILURE: no ::DHandler when " + GetClassName() + " on " + self + " started - DScriptHandler marker missing?")
		}
		base.OnBeginScript()
	}

	function CreateHolder(){
		// Create a Holder; the anchor item the dummys will be attached to.
		if (IsDataSet("DInvAttacher"))								// Already active
			return GetData("DInvAttacher")
		// Create Holder, it will also be a semi archetype for the dummy objects.
		local holder = SetData("DInvAttacher", ::Object.BeginCreate("Marker"))
		local model = DGetParam(_script + "AnchorModel",false)
		if (model){
			if (typeof model == "integer")
				model = ::Property.Get(self,"ModelName")
			::Property.SetSimple(holder,"RenderType", 0)
			::Property.SetSimple(holder,"ModelName", model)
			::Property.SetSimple(holder,"Scale", DGetParam(_script + "AnchorScale",vector(1,1,1)))
			if ("DInventoryMaster" in ::DHandler.Extern)			// This is esp for sub inventories. Frobbing the holder will select the master.
				::Link.Create("ScriptParams", holder, ::DHandler.Extern.DInventoryMaster.self)
		}
		::Property.Add(holder,"ExtraLight")
		::Property.Set(holder,"ExtraLight","Amount (-1..1)",0.35)
		::Property.Set(holder,"FrobInfo","World Action",2)				// Enable FrobWorld
		::Property.SetSimple(holder,"PickBias",7)						// higher focus priority.
		::Property.Add(holder,"Scripts")
		::Property.Set(holder,"Scripts","Script 0", "DInventoryDummy")	// Add subscript for selection.
		Object.EndCreate(holder)
		return holder
	}

	function Update(){
	/* Creates the in world dummys */
		local items = []
		if (GetClassName() == "DInventoryMaster"){					// DSubInventory ignores this.
			foreach (link in Link.GetAll("Contains",::PlayerID)){
				items.append(LinkDest(link))
			}
		}
		foreach (link in Link.GetAll("Contains", self)){			// Items that are stored externally.
			items.append(LinkDest(link))
		}
		if (kDInvMasterExtraInfo){	// Display extra info via overlay.
			::DHandler.OverlayHandlers.DWorldInvOverlay.items.clear()
		}
		local holder = GetData("DInvAttacher")
		// Category counters.
		local itm_count = 0
		local wpn_count = 0
		local mle_count = 0	
		local key_count = 0
		local lp_count	= 0
		local bk_count	= 0
		foreach (item in items){
			if (item == self)
				continue
			local dummy = ::Object.BeginCreate(holder)
			::Physics.DeregisterModel(dummy)
			::Property.SetSimple(dummy, "ModelName",Property.Get(item,"ModelName"))
			::Link.Create("ScriptParams", dummy, item)	// dummy -> item relation for selection.
			::Property.SetSimple(dummy,"RenderType",0)
			// Depending on the item type place it in the world. Weapons left, Keys top, others right.
			if (kDInvMasterExtraInfo > 2){
				local name = null
				if (Link.AnyExist("Contains",item))
					 name = "[" + DScript.GetObjectName(item, true) + "]"
				else name = DScript.GetObjectName(item, true)
				::Property.Add(dummy,"DesignNote")
				::Property.SetSimple(dummy,"DesignNote", name)
			}
			if (::Property.Get(item,"InvType") == 2){			// Weapon
				if (::Object.InheritsFrom(item, "Weapon")){		// Melee
					pos.x = 0.1 - (mle_count / 4) * 0.3
					pos.y = 1
					pos.z = 1 	 - (mle_count % 4) * 0.3
					mle_count++
					::DScript.ScaleToMaxSize(dummy, 0.3)
				} else {										// Arrow
					pos.x = 0.8 - (wpn_count / 5) * 0.16
					pos.y = 0.5 + 0.45 * (wpn_count / 5)
					pos.z = 1 - (wpn_count % 5) * 0.25
					rot.z = 90 + (wpn_count / 5) * 36
					wpn_count++
					::DScript.ScaleToMaxSize(dummy, 0.45)
				}
			} else {											// Item
				if (::Property.Possessed(item,"KeySrc")){		// Keys
					pos.y = 0.6 - key_count * 0.2
					pos.z = 1.4
					rot.y = 90
					key_count++
					//DScript.ScaleToMaxSize(dummy, 0.25)
					if (kDInvMasterExtraInfo > 1){
						::Property.Add(dummy,"DesignNote")
						::Property.SetSimple(dummy,"DesignNote",DScript.GetObjectName(item, true))
					}
				}
				else if (::Property.Possessed(item,"PickSrc")){	// Lockpick
					pos.y = 0.2 - lp_count * 0.4
					pos.z = 1.15
					lp_count++
					if (kDInvMasterExtraInfo < 4){		// Lock pick names are long, remove them.
						::Property.Remove(dummy,"DesignNote")
					}
				}
				else if (::Property.Possessed(item,"Book"))		// Books placed at the bottom.
				{
					pos.x = 0.3 - (bk_count / 5) * 0.28
					pos.y = 0.5 - (bk_count % 5) * 0.28			// 5 per row
					pos.z = 0.1
					bk_count++
				}
				else 
				{	// Normal Item
					pos.x = 0.8 - (itm_count % 4) * 0.25 - (itm_count / 16) * 1.1	// move them slightly forward
					//if (itm_count > 15)
						//pos.x = 0 - (itm_count % 4) * 0.25
					pos.y = -0.2 - (itm_count % 4) * 0.25 //+ ((itm_count / 16) % 4) * 0.5
					if (itm_count > 15)
						pos.y = -2.2 + (itm_count / 16) + (itm_count % 4) * 0.25 // continues behind the player.
					pos.z = 0.9 - ((itm_count / 4) % 4) * 0.34
					itm_count++
				}
				::DScript.ScaleToMaxSize(dummy, 0.25)
			}
			local link = ::Link.Create("DetailAttachement", dummy, holder)
			::LinkTools.LinkSetData(link, "rel pos", pos + pos_offset)
			::LinkTools.LinkSetData(link, "rel rot", rot + rot_offset)
			rot.y = 0
			rot.z = 90
			pos.x = 1
			::Object.EndCreate(dummy)
			if (kDInvMasterExtraInfo){	// Display extra info via overlay.
				::Property.CopyFrom(dummy,"StackCount",item)
				::DHandler.OverlayHandlers.DWorldInvOverlay.items.append(dummy)
			}
		}
	}

#	|-- Message Handlers --|	
	function OnTimer(){
		if (message().name == "DCheckDistance" && IsDataSet("DInvAttacher")){
			if ((Object.Position(::PlayerID) - Object.Position(GetData("DInvAttacher"))).Length() > 3)
				DoOff()
			else
				SetOneShotTimer("DCheckDistance", 1)
		}
		base.OnTimer()
	}
	
# |-- DoOn & DoOff --|	
	function DoOn(DN){												
		if (!::PlayerID)													// Each item gets selected during load.
			return
		if (message().message == "FrobInvEnd" && IsDataSet("DInvAttacher"))	// Toggle
			return DoOff()
		if (IsDataSet("DInvAttacher"))										// already open (InvSelect/InvFocus re-fire): don't create a duplicate dummy set.
			return
			
		if (typeof anchor_offset != "vector"){								// BeginScript died mid-init (construction order) - retry once.
			OnBeginScript()
			if (typeof anchor_offset != "vector"){
				print("DScript FAILURE: " + _script + "AnchorPosition on " + self + " did not evaluate to a vector - using the default.")
				anchor_offset = ::vector(0.3,0,0)
			}
			if (typeof anchor_rotation != "vector")
				anchor_rotation = v_zero
		}
		local v = vector()
		Object.CalcRelTransform(::PlayerID, ::PlayerID, v, v_zero, 4, 0)	// vector from camera to player, so negate it. v_zero will stay 0
		// Rotation, Position to allow user offset.
		Object.Teleport(CreateHolder(), -v + anchor_offset, anchor_rotation,::PlayerID)
		if (kDInvMasterExtraInfo)											// Display Stack
			::DHandler.NewOverlay("DWorldInvOverlay", cDWorldInvOverlay)
		Update()
		//::Property.Set(CreateHolder(),"Scripts","Script 1", "DSpy")	// Add subscript for selection.
		SetOneShotTimer("DCheckDistance", 1)
	}

	function DoOff(DN = null){
		if (kDInvMasterExtraInfo)
			::DHandler.EndOverlay("DWorldInvOverlay")
		// Object.Teleport(::DHandler.GetData("DInvAttacher"),v_zero,v_zero)	// move it away, less destroy n create method
		::Object.Destroy(ClearData("DInvAttacher"))
	}
}

#############################################
class DSubInventory extends DInventoryMaster
/* Same as InventoryMaster but only displays its own contents. */
{
	beenremoved = false
	
	function OnBeginScript(){	// Making sure ::DHandler is constructed
		base.OnBeginScript()						// init the offset members first - registration below can fail.
		if (DGetParam(_script + "Name", false)){
			if (::DHandler)							// script construction order is arbitrary - the handler may not exist yet.
				::DHandler.RegisterExternHandler("SubInv" + DGetParam(_script + "Name"),this)
			else
				print("DScript FAILURE: no ::DHandler when " + GetClassName() + " on " + self + " started - DScriptHandler marker missing?")
		}
	}
	 
	// Idea to remove the Inventory if it is empty, but if the last item is temporarily given to the player
	//  DUseInventory will add it again. This would only work if the contained items are added manually without scripts.
	// #NOTE Discontinued.
	/*function OnContainer(){
		if (message().event == eContainsEvent.kContainRemove 
			&& DGetParam(_script + "RemoveIfEmpty", true)
			&& !Link.AnyExist("Contains", self)){
			::print("remove me")
			beenremoved = true
			::Container.Remove(self)
			Object.Teleport(self,vector(),vector(),::DHandler.self)
		} else if (message().event == eContainsEvent.kContainAdd && beenremoved && ::Container.IsHeld(OBJ_WILDCARD,self) == ECONTAIN_NULL){
			local selection = DarkUI.InvItem()
			::print("eection " + DScript.GetObjectName(selection))
			::Container.Add(self, ::PlayerID)
			DarkUI.InvSelect(selection)
		}
	}*/
	
}
#############################################
class DInventoryDummy extends SqRootScript
/* Selects the real item. If the item has DUseInventoryMaster it will be moved to the player. */
{
	OnFrobWorldEnd = function(){
		local real = LinkDest(Link.GetOne("ScriptParams",self))
		if ("DInventoryMaster" in ::DHandler.Extern)		// a pure DSubInventory setup has no master registered (proper sub routing needs a back-link).
			::DHandler.Extern.DInventoryMaster.DoOff()
		SendMessage(real,"Selecting")											// For Subcontainers.
		if (::Container.IsHeld(::PlayerID,real) == ECONTAIN_NULL)
			::Container.Add(real, ::PlayerID)
		DarkUI.InvSelect(real)
	}	
}
############################################
class DUseInventoryMaster extends DBasics
/* Moves the item into a SubInventory. */
{
exception = null						// Fixes deselection. If an item is picked up that does belong in an inventory but the inventory is not held.

	function GetInventory(){
		local sub = DGetParam("DUseSubInventory", null, userparams())
		if (sub){
			if (typeof sub == "string"){
				// Check if category:
				if (sub.tolower() == "auto"){
					foreach (key, entry in ::DHandler.Extern){
						if (::startswith(key, "SubInv")){
							if (::Object.InheritsFrom(self, ::Object.Archetype(entry.self)))
								return sub = entry.self
						}
					}
				}
				else
				{
					if ("SubInv" + sub in ::DHandler.Extern)
						 sub = ::DHandler.Extern["SubInv" + sub].self
					else {
						sub = ::DScript.StringToObjID(sub)		// Can also be a concrete item name if it was not a category.
					}
				}
			}
		}
		if (typeof sub == "string")						// "auto" (or unresolved) with no match - fall back to the master.
			sub = OBJ_NULL
		if (sub <= OBJ_NULL){								// In case it's not found or an archetype.
			return DHandler.Extern.DInventoryMaster.self
		}
		return sub
	}
//	|-- Message Handlers --|
	function OnDarkGameModeChange(){
		if (!message().resuming && !message().suspending){ 	// Game mode Init, doing it OnContained is messier.
			OnCheckStatus()
		}
	}
	
	function OnContained(){
		if (message().event == eContainsEvent.kContainAdd && message().container == ::PlayerID){
			local sub = GetInventory()
			DPrint("Would like to go to " + DScript.GetObjectName(sub,true) + sub)
			if (::Container.IsHeld(OBJ_WILDCARD,sub) == ECONTAIN_NULL){	// If the subinventory is not held, move it to the player.
				//DoOn()
				exception = true
				::Container.Add(sub, ObjID("player"))									// Even if sub sub, this should be fine.
				OnSelecting()
				::DarkUI.InvSelect(self)
			}
		}
	}
	
	function OnInvDeSelect(){
		PostMessage(self,"CheckStatus")		// Can't differentiate between drop->deselect or simple deselect. Need to check back later.
	}
	
	function OnInvDeFocus()
		OnInvDeSelect()

//	|-- Custom Messages
	function OnSelecting(){					// Send from dummy.
		::Container.Add(self, ::PlayerID)
	}
	
	function OnCheckStatus(){
		if (exception)
			return exception = null
		if (Container.IsHeld(ObjID("player"),self) != ECONTAIN_NULL){	// Values from -3 to 0, Generic Contents should be 0. PlayerID not present.
			::Container.Add(self, GetInventory())
		}
	}

}

}	// END OF DInventory scripts.

if (GetDarkGame() != 1 && kDisplayTotalLoot){	// Thief only and if user wants it.

class LootSounds extends DBasics
{
/* Replacement for the standard LootSounds scripts. Appends / TotalLoot, behind Loot objects.*/
	
	TotalLoot = [0]							// Non scalar members are shared between instances.
	fields 	  = ["Gold","Gems","Art"]
	
	function GetLootFromObj(obj){
		if (!::Property.Possessed(obj,"Loot"))
			return
		foreach (field in fields){
			TotalLoot[0] += ::Property.Get(obj,"Loot",field)
		}
	}

	function GetAllLoot(){								// Would likt to do this without a QVar
		if (TotalLoot[0])								//  but the recalculations after SaveGame loads when some loot is picked up doesn't match.
			return TotalLoot[0]
		if (Quest.Exists("DTotalLoot"))
			return TotalLoot[0] = Quest.Get("DTotalLoot")
		::DScript.GetAllDescendants.call(this, "IsLoot", null, true, GetLootFromObj)	#NOTE that's how to get values from multiple objs.
		Quest.Set("DTotalLoot", TotalLoot[0])
		return TotalLoot[0]
	}

	function OnContained()
	{	// Copied from gen and adjusted.
      if(message().event != eContainsEvent.kContainRemove
        && message().container == ObjID("player")
        && GetTime()>0.1)
		{
			local schem = null
			if(::Object.InheritsFrom(self,"IsLoot")){
				schem = Object.Named(DGetParam("LootSoundsTreasure","pickup_loot"));
				::DScript.RenameItemHack(self, ::DScript.GetObjectName(self,true) + " / " + GetAllLoot())
			}
			else
				schem = ::Object.Named(DGetParam("LootSoundsItem","pickup_power"));

			if(schem!=OBJ_NULL) ::Sound.PlaySchemaAmbient(self, schem);
		}
    }
}
}

#######################################
class DRenameItem extends DTrigger
/* Renames the inventory description of an item, first tests if there is language support for the new name, to be more specific if there is an Name_ entry in a objnames.str file. If not sets it to the specific value. 
	{} = item to rename
	{NewName} : by default the ModelName, can be a name from objnames.str (without Name_) or a totally free one.
	{Append}  : Appends a value
	{Append} = [Timer]Delay, periodic update.
		When the Timer runs out DRenameItemTOff messages are sent;
	
*/
#######################################
{	
	function ReplaceItemNameFromRes(item, newname){
	/* Adjusts newname if there is language support for the new type (objnames.str), if so returns true, else false and newtype stays the same. 
		#NOTE needs a string() object for reference! */
		// First try language support
		::Property.SetSimple(item,"GameName","Name_" + newname)
		// Check if there is language support:
		local name = Data.GetObjString(item, "objnames")
		if (name == "")
			return false
		newname.constructor(name)					// Magic..., sadly this needs a string ref and doesn't work directly with the string.
		return true
	}
	
	/*#NOTE Two liner approach with language detection
		local newname = string(name_to_test)
		::DScript.RenameItemHack(item, (ReplaceItemNameFromRes(item, newname), newname), append) 
		
		A more native approach would be this - as ReplaceItemNameFromRes already changes the name and tests if it is valid. And only hacks if it is not.
		local newname = string(name_to_test)
		if (!ReplaceItemNameFromRes(item, newname))
			::DScript.RenameItemHack(item, newname)
	*/
	
	# |-- On / Off --|
	function DoOn(DN, timer = null){
		/* Each copy can rename one item.*/
		
		if (DGetParam(_script + "NoRestart", false, DN) && IsDataSet(_script + "Ticks"))
			return
			
		local item 		= ::DScript.StringToObjID(DGetParam(_script, self, DN))	// T-252: an id - the timer data is text, a name can't be read back.
		local newname	= string(DGetParam(_script+"NewName", Property.Get(item,"ModelName"), DN)) // need a reference for rename function.
		local append 	= DGetParam(_script+"Append", "", DN).tostring()
			
		// Backup? If the property is not set. It will be removed only and the archetype name appears again, else store it.
		if (Property.PossessedSimple(item, "GameName") && !IsDataSet(_script+"OrgName"))	// only the FIRST rename sees the real original.
			SetData(_script+"OrgName", Property.Get(item,"GameName"))
		
		// Language support found and nothing special. EXIT
		if (!(ReplaceItemNameFromRes(item, newname) && append == "")){			// If there is language support and nothing special we are done.
			DPrint("Native name not found or appending stuff on: " + newname)
			if (::startswith(append, "[Timer]")){
				append = DCheckString(append.slice(7)).tointeger()				// slice away [Timer] and make really sure it's integer.	
				// If a Timer is already running.
				if (!IsDataSet(_script + "Ticks"))								// TODO: This does not reset the past ms.
					DSetTimerData("DRenameItem", 1.0, _script, item, newname)	// Store all data in the timer.
				
				SetData(_script + "Ticks", append)
				append = append / 60 + ":" + append % 60 						// ("min, seconds") format.
			}
			::DScript.RenameItemHack(item, newname, append)
		}
		// Send TOn only when it is specified
		if (_script + "TOn" in DN)
			TriggerMessages("On", DN)
	}
	
	function DoOff(DN){
		ClearData(_script + "Ticks")					// stop a running [Timer] countdown - it re-applied the hack one tick after the restore.
		if (GetData(_script+"OrgName"))
			::Property.SetSimple(DGetParam(_script, self, DN),"GameName",GetData(_script+"OrgName"))
		else
			::Property.Remove(DGetParam(_script, self, DN), "GameName")
	}
	
	# |-- Handlers --|
	// Add a Countdown to an item:
	function OnTimer(){
		if (message().name == "DRenameItem"){
			local data = DGetTimerData(message().data)
			_script = data[0]
			if (!IsDataSet(_script + "Ticks")){				// countdown was cancelled by DoOff
				_script = GetClassName()
				return base.OnTimer()
			}
			try {
				local append = GetData(_script + "Ticks") - 1
				if (append == 0){
					local blockRestart = DGetParam(_script + "NoRestart", null) > 1	// #NOTE null < anything = true
					DoOff(userparams())
					if (blockRestart)									// T-115: DoOff clears Ticks, and Ticks is the very
						SetData(_script + "Ticks", 0)					// marker DoOn tests for - put the marker back.
					TriggerMessages("Off", userparams())
					_script = GetClassName()							// restore before the early return (T-91)
					return
				}
				SetData(_script + "Ticks", append)
				append = ::format("%d:%02d", append / 60, append % 60)  	// ("min, seconds")
				::DScript.RenameItemHack(data[1].tointeger(), data[2], append)
				DSetTimerData("DRenameItem", 1.0, data[0], data[1], data[2])	// repeat 1.0 seconds
			}
			catch (err){
				_script = GetClassName()								// T-91: TriggerMessages restores only its entry name, the copy's.
				throw err
			}
			_script = GetClassName()										// Resetting to make sure.
		}
		base.OnTimer()
	}

	function OnCreate(){
		//#NOTE: FIX: Items with stacks get copied when dropped when a Timer is active they permanently have the time attached.
		//				Only possible if this script operates on self, else there is no message to the script.
		local DN = userparams()					// T-17: OnCreate has no DN parameter - the raw reference below threw.
		if (DGetParam(_script, self, DN) == self && ::startswith(DGetParam(_script + "Append", "", DN).tostring(), "[Timer]"))
			Property.Remove(DGetParam(_script, self, DN), "GameName")
		if (RepeatForCopies(::callee()))
			base.OnMessage()					// If there is a On Trigger for Create it will set it again.
	}

}
#########################################

## |-- DTweqDevice --| ##
class DTweqDevice extends DBaseTrap
{
	DefOn = "FrobWorldEnd"
	# |-- Constructor --|
	constructor(){
		//Start reverse joints in reverse position.
		if (!_script)				//_script is not yet set.
			base.constructor()
		
		local DN 	 = userparams()
		// Don't adjust point pos.
		if ( DGetParam(_script+"NoFix",false,DN) )
			return
		local objset  =         DGetParam(_script+"Target", self, DN, kReturnArray)
		local joints  = ::DScript.SplitAny(DGetParam(_script+"Joints","1,2,3,4,5,6",DN).tostring(),"[,]") // All, overkill but why not.
		local control = 	    DGetParam(_script+"Control", false, DN)
		
		// Skip if not used for Joint Tweq
		if ( control && control != eTweqType.kTweqTypeJoints)
			return
		// will set the Tweq start position if Reverse		
		foreach (obj in objset)
		{
			if (!Property.Possessed(obj,"CfgTweqJoints"))
			{
				#DEBUG WARNING
				DPrint("WARNING: Object " + obj +" has no Tweq->Joints property")
				continue
			}
			Property.Add(obj, "JointPos")	// is also set by tweq on BeginsSript.
			foreach (j in joints)
			{
				// rate-low-high(1) has no number.	// TODO test for 0
				if (j[0] == '-')
					Property.Set(obj, "JointPos", "Joint "+j.slice(1), Property.Get(obj,"CfgTweqJoints","    rate-low-high"+(j=="-1"?"":j.slice(1))).z)
				else
					Property.Set(obj, "JointPos", "Joint "+j		 , Property.Get(obj,"CfgTweqJoints","    rate-low-high"+(j=="1"?"":j)).y) 							//TODO check this for rotating.
			}
		}
		RepeatForCopies(::callee())
	}
	
//	|-- DoOn --|
	function DoOn(DN)
	{
		local objset  = 		DGetParam(_script+"Target", self, DN, kReturnArray)
		local joints  = ::DScript.SplitAny(DGetParam(_script+"Joints", "1,2,3,4,5,6", DN).tostring(), "[,]")
		local TweqType = 		DGetParam(_script+"Control", false, DN)	// see eTweqType in API-reference or DScript documentation. 2 for example is joints.
		
		foreach (obj in objset)
		{
			// Joints are only touched for the Joints tweq; mirror the constructor's guards.
			local dojoints = !TweqType || TweqType == eTweqType.kTweqTypeJoints
			if (dojoints && !Property.Possessed(obj,"CfgTweqJoints")){
				#DEBUG WARNING
				DPrint("WARNING: Object " + obj +" has no Tweq->Joints property")
				dojoints = false
			}
			if (dojoints)
			foreach (j in joints)
			{
				local reverse = false
				if (j[kGetFirstChar] == '-'){
					reverse = true
					j = j.slice(kRemoveFirstChar)
				}
				local current = Property.Get(obj,"StTweqJoints","Joint"+j+"AnimS")	// each joint's own state - one shared value leaked reversals between joints
				if (reverse)
					current = current ^ TWEQ_AS_REVERSE			// XOR reverses the reverse
				Property.Set(obj, "StTweqJoints", "Joint"+j+"AnimS", current | TWEQ_AS_ONOFF)	//is always On.
			}
			
			// By default is does not control the tweqs to not interfere with activation via nativ StdController scripts.
			if (TweqType != false)
				ActReact.React("tweq_control", TRUE, obj, obj, TweqType , eTweqDo.kTweqDoContinue, TWEQ_AS_ONOFF)		
		}
	}
}

#########################################
class DDrunkPlayerTrap extends DBaseTrap
#########################################
/*On TurnOn makes you drunk a TurnOff sober.
Multiple Ons from the same source will reset the timer and will do a FadeIn again. Multiple sources DO stack.

Optional parameters:
DDrunkPlayerTrapStrength        regulates the strength basically every number can be used I would suggest something between 0 and 2                default=1
DDrunkPlayerTrapInterval        a second regulator how often the effect is applied. With a lower interval higher strength becomes more acceptable.         default[seconds]=0.2 
DDrunkPlayerTrapLength         How long the effect will last in seconds. Use 0 for until TurnOff is received                                    default[seconds] = 0    
DDrunkPlayerTrapFadeIn        Fades in the effect over the given time at the end the full strength is used.                                default[seconds] = 0
DDrunkPlayerTrapFadeOut        Only works if Length is set! Will gradually make the effect weaker over the last given seconds.                    default[seconds] = 0
DDrunkPlayerTrapMode            The effect is made up by 1) shaking the camera and 2) Pushing the player.(left/right/forward).                     default = 3

By setting Mode to 1 or 2 you can use one effect only. Especially for Mode=2 higher Strength values can be used.

----

Tried to make a Wave Like movement but have jet so succeed. SO it is more like a pushing arround.

######################################### */	
{

	function SpeedService(){
		return GetDarkGame() == 1 ? ::ShockGame : ::DrkInv	// T-170: DrkInv is Thief-only, SS2 has the speed controls on ShockGame
	}

static eDrunkData = 
	{
		Strength 	= 0
		Interval 	= 1
		Length	 	= 2
		FadeInTime 	= 3
		FadeOutTime = 4
		Mode		= 5
		CurrentFade = 6
	}

	function DoOn(DN)
	{
		if (IsDataSet("DrunkTimer"))
			KillTimer(GetData("DrunkTimer"))

		//strenghth 0-2 advised
		local l = DGetParam(_script + "Interval", 0.2, DN)
		SpeedService().AddSpeedControl("DDrunk", 0.8, 1); //Makes the Player slower
		//Saving all the Parameter Data in the Timer to make it SaveGame compatible.
		SetData("DrunkTimer", DSetTimerData("DrunkTimer",
											l,											// Delay for the timer
											DGetParam(_script + "Strength",1,DN),	// [0] = Strength
											l,											// [1] = Interval
											DGetParam(_script + "Length",	0,DN),	// [2] = Length
											DGetParam(_script + "FadeIn",	0,DN),	// [3] = FadeInTime
											DGetParam(_script + "FadeOut",0,DN),	// [4] = FadeOutTime
											DGetParam(_script + "Mode",	3,DN),	// [5] = Modes
											0))											// [6] = CurrentFrame
	}

	function OnTimer()
	{
		local mn = message()
		if (mn.name == "DrunkTimer")
		{
			// And this function looks kinda drunk too, I know...
			// Retrieve the data
			local mnA = DGetTimerData(mn.data)
			for (local i = 0; i <= 4; i++)
			mnA[i]						= mnA[i].tofloat()
			mnA[eDrunkData.Mode]		= mnA[eDrunkData.Mode].tointeger()
			mnA[eDrunkData.CurrentFade]	= mnA[eDrunkData.CurrentFade].tointeger() + 1
			local strengthCurrent = mnA[eDrunkData.Strength]
			
			// Check if we should continue.
			if (mnA[eDrunkData.Length] <= 0 || ( mnA[eDrunkData.CurrentFade] < mnA[eDrunkData.Length] / mnA[eDrunkData.Interval] ))
			{
				// Continue. Start a new Timer.
				// T-46: re-serialize in enum order - slots 3/4 wrote Length/FadeInTime into FadeInTime/FadeOutTime.
				SetData("DrunkTimer", DSetTimerData("DrunkTimer", mnA[eDrunkData.Interval], mnA[eDrunkData.Strength], mnA[eDrunkData.Interval], mnA[eDrunkData.Length], mnA[eDrunkData.FadeInTime], mnA[eDrunkData.FadeOutTime], mnA[eDrunkData.Mode], mnA[eDrunkData.CurrentFade]))
			}
			else 
				DoOff()

			// Do FadeIn? Reduce the Strength effect and increase it slowly.
			// T-46: fade windows read Length/FadeInTime where FadeInTime/FadeOutTime were meant; ramps now scale Strength.
			if (mnA[eDrunkData.CurrentFade] < ( mnA[eDrunkData.FadeInTime] / mnA[eDrunkData.Interval] ))
				strengthCurrent = mnA[eDrunkData.Strength] * mnA[eDrunkData.CurrentFade] * mnA[eDrunkData.Interval] / mnA[eDrunkData.FadeInTime]

			if (mnA[eDrunkData.Length] > 0){	//Do FadeOut
				if (mnA[eDrunkData.FadeOutTime] > 0 && mnA[eDrunkData.CurrentFade] > (mnA[eDrunkData.Length] - mnA[eDrunkData.FadeOutTime]) / mnA[eDrunkData.Interval]){
					strengthCurrent = mnA[eDrunkData.Strength] * (mnA[eDrunkData.Length]/mnA[eDrunkData.Interval]-mnA[eDrunkData.CurrentFade])/(mnA[eDrunkData.FadeOutTime]/mnA[eDrunkData.Interval])
				}
			}
			local seed 		= Data.RandInt(-1,1) * 70				// Sway in one direction
			local ofacing 	= (Camera.GetFacing().z + seed) * kDegToRad
			local orthv 	= vector(cos(ofacing), sin(ofacing), 0)	//Calculates the orthogonal vector, so relative left/right(forward) on the screen.
			// low prio TODO: Make the movement swaying some function.
			//Rotate and push the player.
			if (1 & mnA[eDrunkData.Mode])	//Rotate
				{
				Property.Set(::PlayerID,"PhysState", "Rot Velocity",
								vector( Data.RandFltNeg1to1() * strengthCurrent, 
										Data.RandFltNeg1to1() * strengthCurrent, 
										Data.RandFltNeg1to1() * strengthCurrent * 4 ) )
				}
			if (2 & mnA[eDrunkData.Mode])	// Push forward
				Physics.SetVelocity(::PlayerID, orthv * (2*strengthCurrent) )
		}
		base.OnTimer()		// T-251: Delay, Repeat and capacitor falloff are timers too.
	}

	function DoOff(DN=null)
	{
		SpeedService().RemoveSpeedControl("DDrunk");
		KillTimer(ClearData("DrunkTimer"))
	}

}


// |-- Seamless Teleport Scripts --|
####################  Portal Scripts ###################################
class DTPBase extends DBaseTrap
/*Base script. Has by itself no ingame use.*/
#########################################
{

	function DTeleportation(who, where){	
		if (Property.Possessed(who, "AI_Patrol")){				// If we are teleporting an AI that is patrolling, we start a new patrol path. Sadly a short delay is necessary here
			Property.SetSimple(who,"AI_Patrol", false);
			Link.DestroyMany("AICurrentPatrol",who, OBJ_WILDCARD);
			SetOneShotTimer("AddPatrol", 0.2, who);
		}
		Object.Teleport(who, where, Object.Facing(who), 0);		// Where takes absolute world positions, keeps rotation.
	}

	function OnTimer(){
		if (message().name == "AddPatrol"){
				Property.SetSimple(message().data, "AI_Patrol", true);	
			//Link.Create("AICurrentPatrol", msg.data, Object.FindClosestObjectNamed(msg.data,"TrolPt"));		//Should not be necessary to force a patrol link.
		}
		base.OnTimer()
	}	
		
	function GetTeleportVector(){
		//New parameter grabbing [ScriptName]XYZ=<x,y,z.
		local DN = userparams();
		local v = DGetParam( _script + "XYZ", false, DN)
		if (v)
			return v

//Is one of my first scripts and still uses old non Standard Parameter fetching.
		local x = ("DTpX" in DN)? DN.DTpX : 0;		// T-44: y and z assigned to x, so DTpY/DTpZ were dead.
		local y = ("DTpY" in DN)? DN.DTpY : 0;
		local z = ("DTpZ" in DN)? DN.DTpZ : 0;
		
		if (x != 0 || y != 0 || z != 0)
			return ::vector(x,y,z)
		return null
	}

}

#########################################
class DTeleportPlayerTrap extends DTPBase
#########################################
{
/*
Player is moved to the triggered object OR moved by x,y,z values specified in Editor->Design Note via DTpX=,DTpY=,DTpZ= For example DTpX=-3.5,DTpZ=10)
If any of the DTp_ parameters is specified and not 0 these have priority.
*/
	function DoOn(DN){
		local victim = ::PlayerID
		local dest = GetTeleportVector()
		
		if (dest)											// T-43: branches were inverted - null offset ended in Position + null.
			dest = (Object.Position(victim) + dest);		// move relative by the DTp offset
		else
			dest = Object.Position(self);					// no offset: teleport to the trap object
		
		DTeleportation(victim,dest);
	}
	
}

#########################################
class DTrapTeleporter extends DTPBase
#########################################
/*Target default: &Control Device
Upon receiving TurnOn teleports a ControlDevice linked object to this object and keeps the original rotation of the object.
Further by default currently non-moving or non-AI objects will be static at the position of the TrapTeleporter and not affected by gravity until their physics are enabled again - for example by touching them.
By setting DTeleportStatic=0 in the Editor->Design Note they will be affected by gravity after teleportation. Does nothing if Controls->Location is set.
Design Note Example, which would move the closest Zombie to this object.
DTeleportStatic=0
DTrapTeleporterTarget=^Zombie types 
#########################################*/
{
	function DoOn(DN){
		local dest   = Object.Position(self)
		local target = DGetParam( _script + "Target", "&ControlDevice", DN, kReturnArray)
		foreach (t in target){
			DTeleportation(t, dest);
			if (!DGetParam("DTeleportStatic", true, DN)){
				Physics.SetVelocity(t, vector(0,0,1)); 		//There might be a nicer way to re enable physics
				Physics.Activate(t)
			}
		}
	}
	
}

#########################################
class DPortal extends DTPBase
#########################################
/*
DefOn ="PhysEnter"
Default Target = Entering Object. (not [source]! with sPhysMsg upgrade now it is.)
Teleports any entering object (PhysEnter).
Either by x,y,z values specified in the Design Note (these have priority) via DTpX=;DTpY=;DTpZ= or to the object linked with ScriptParams.
Unlike DTeleportPlayerTrap this script takes the little offset between the player and the portal center into account, which enables a 100% seamless transition - necessary if you want to trick the player.
Tipp: If you use the ScriptParams link and want a seamless transition, place the destination object ~3 units above the ground.
Design Note Example:
DTpX=-3.5;DTpZ=10
DPortalTarget="+player+#88+@M-MySpecialAIs"
#########################################*/
{
	DefOn	= "PhysEnter"

	function OnBeginScript(){	//The Object has to react to Entering it.
		Physics.SubscribeMsg(self, ePhysScriptMsgType.kEnterExitMsg)
		base.OnBeginScript()
	}

	function OnEndScript(){
		Physics.UnsubscribeMsg(self, ePhysScriptMsgType.kEnterExitMsg)
		base.OnEndScript()
	}

	function DoOn(DN){
		//As PhysEnter sometimes fires twice and so a double teleport occures we make a small delay here, the rest is handled in the base script. As OnTimer() is there. :/
		if(IsDataSet("PortalTimer")){
			KillTimer(GetData("PortalTimer"));
		}
		SetData("PortalTimer", 
				SetOneShotTimer("GoPortal", 0.1, 
					::DScript.ArrayToString(
						DGetParam(_script + "Target", SourceObj, DN, kReturnArray)			// T-99: _script for Copies. T-250: [source] is transObj on PhysEnter, and survives Delay.
				)));
	}

	function OnTimer(){
		if (message().name == "GoPortal"){
			local dest = GetTeleportVector();
			if (dest == null){	// T-45: GetTeleportVector returns null, not false - the ScriptParams fallback never ran.
				if (!Link.AnyExist("ScriptParams", self)){		// T-259: LinkDest(0) would teleport by minus the portal position
					DPrint("ERROR: no destination. Set " + _script + "XYZ, or link the destination with ScriptParams.", kDoPrint, ePrintTo.kUI | ePrintTo.kMonolog)
					return base.OnTimer()
				}
				dest = (Object.Position( LinkDest(Link.GetOne("ScriptParams", self))) - Object.Position(self));
			}
			local targets = DGetTimerData(message().data)
			foreach (obj in targets){
				obj = obj.tointeger()
				DTeleportation(obj, Object.Position(obj) + dest)
			}
		}
		
		base.OnTimer()
	}
	
}
###################################End of Teleporter Scripts###################################

#########################################
class DModelByCount extends DStackToQVar
{
/* Will change the model depending on the stacks an object has. The Models are stored in the TweqModels property and thus limited to 5 different models. Model 0,1,2,3,4 will be used for Stack 1,2,3,4,5 and above.
#########################################*/
	constructor()		//If the object has already more stacks. TODO: Check Create statement and Constructor do the same thing twice.
	{
		local stack = GetProperty("StackCount") - 1
		if (stack > 5)
			stack = 5		
		Property.SetSimple(self, "ModelName", GetProperty("CfgTweqModels","Model "+stack))
		base.constructor()
	}
//	|-- DoOn --|
	function DoOn(DN)
	{
		local stack = StackToQVar(DGetParam(_script + "Var", Property.Get(self,"TrapQVar"), DN)) - 1	// -1 for Tweq Slot. T-253: writes the QVar like DStackToQVar.
		
		//Limited to 5 models
		if (stack > 5)
			stack = 5
			
		//When an object gets dropped
		if (message().message == "Create")
			Property.SetSimple(self, "ModelName", Property.Get(self,"CfgTweqModels", "Model 0"))
			
		//Change appearance in the inventory.
		local obj = GetObjOnPlayer(Object.Archetype(self))
		Property.SetSimple(obj, "ModelName", Property.Get(obj, "CfgTweqModels", "Model "+stack))
	}
}
###############################################################
class DDirector extends DObjectPanTo
###############################################################
{
	Path 		= null
	DefOff		= null
	ending		= false		// T-245: set by OnEndScript, the camera must not be re-attached. Not SetData: a quickload resumes the ride.
	
	/* T-246: data "Waypoint" is the ride: the waypoint index, set while a ride runs. "Active" belongs to DObjectPanTo
		(pan timer handle / per-frame key), which overwrites and clears it - the two must not share a slot. */

	function FrameUpdate(script = null){
		if (Viewers || (script != null && TOwner(script, "T") != null))
			return base.FrameUpdate(script)
		if (!IsDataSet("Waypoint"))
			return
		// After a load: the pan members are gone. Restore them and the pan timer without restarting the ride (DoOn).
		local DN = userparams()
		if (DGetParam(_script + "FixedTime", true, DN)){
			DN[_script + "Interval"] <- 1.0/30
			ClearData("Active")							// FixedTime=0 keeps it: the per-frame entry is re-registered in OnBeginScript
		}
		base.DoOn(DN)
		SetNextTarget(Path[GetData("Waypoint")])
	}
	
	function GetPath(){
		Path = [LinkDest(Link.GetOne("TPathInit",self))]
		::DScript.ObjectsInPath("TPath", Path)
		if (DPrint("Objects in camera path: ") && "DTestTrap" in ::getroottable())
			::DTestTrap.DumpTable(Path)
	}
	
	function SetNextTarget(cur_point){
		if (Link.AnyExist("ScriptParams", cur_point)){
			local link = Link.GetOne("ScriptParams", cur_point)
			target = LinkDest(link)
			try speed = LinkTools.LinkGetData(link, "").tofloat()		// guard: empty/non-numeric link data must not kill the ride
			catch(e) speed = 0
			if (!speed)
				speed = DGetParam(_script + "PanSpeed", 3)
		}
		else {
			if (_script + "Target" in userparams()){
				target 	= DCheckString(userparams()[_script + "Target"])
				speed 	= DGetParam(_script + "PanSpeed", 3)
			}
			else {
				target = Path[(GetData("Waypoint")+1) % Path.len()]	// face the next marker; T-247: after the last comes the first.
				speed  = DGetParam(_script + "PanSpeed", 3)
			}
		}
	}

# 	|-- Message Handlers --|
	function WaypointTargets(mssg, leave, idx, DN){
	/* Targets of a waypoint message: On<msg>Target > On<msg>TDest > Target > TDest > ScriptParams links whose data is idx. */
		local cname = typeof this									// not GetClassName(): that carries a "T" in T mode
		local targets = DGetParam("On" + mssg + "Target",
							DGetParamRaw("On" + mssg + "TDest",
							DGetParamRaw(cname + "Target",
							DGetParamRaw(cname + "TDest", OBJ_NULL, DN)
							, DN), DN), DN, kReturnArray)
		# Check all ScriptParams links and check if their data matches the current waypoint idx.
		if (!targets.len() || targets[0] == OBJ_NULL){	// Empty or obj 0. 				// Fallback to script params
			targets.clear()
			foreach(link in Link.GetAll("ScriptParams", self)){
				local data = LinkTools.LinkGetData(link, "")
				if (data == null || data == "")
					continue
				local didx = null
				try didx = ::abs(data.tointeger()) catch(e) continue		// unrelated/non-numeric ScriptParams data
				if (didx == idx && (data[0] >= '0' || (!leave && data[0] == '+') || (leave && data[0] == '-')))
					targets.append(LinkDest(link))
			}
		}
		return targets
	}

	function IsWaypointName(name){
	/* T-211: the "On<msg>" names the waypoint messages relay under - only these, so another script's "On…" timers stay its own. */
		return ::startswith(name, "OnReached") || ::startswith(name, "OnLeaving") || name == "OnCanceled"
	}

	function ReportWrongTKeys(DN){
	/* Editor only (T-215): ReachedWaypoint<n> and Canceled relay as On, LeavingWaypoint<n> and ReachedEndpoint
		(data2 = TRUE) as Off - the other direction's On<msg>T<OnOff> key is never read. */
		foreach (key, value in DN){
			if (typeof key != "string")
				continue
			local wrong = ::endswith(key, "TOn")? "On" : ::endswith(key, "TOff")? "Off" : null
			local name = wrong? key.slice(0, -(wrong.len() + 1)) : null
			if (!name || !IsWaypointName(name))
				continue
			local relays = (::startswith(name, "OnLeaving") || name == "OnReachedEndpoint")? "Off" : "On"
			if (relays != wrong)
				DPrint("WARNING: " + key + " is ignored - " + name + " relays as " + relays + "; use " + name + "T" + relays, kDoPrint, ePrintTo.kMonolog | ePrintTo.kUI | ePrintTo.kLog)
		}
	}

	function WaypointRepeatNames(DN){
	/* Waypoint names with a T delay in the Design Note: "OnReachedWaypoint1TDelay" -> "OnReachedWaypoint1". */
		local names = []
		foreach (key, value in DN){
			if (typeof key == "string" && ::endswith(key, "TDelay") && IsWaypointName(key.slice(0, -6)))
				names.append(key.slice(0, -6))
		}
		return names
	}

	function StopWaypointRepeats(DN = null){
	/* Ends every running waypoint T repeat (timer or per-frame): nothing sends their inverse message. */
		local old = _script
		try {
			foreach (name in WaypointRepeatNames(DN? DN : userparams())){
				_script = name + "T"
				DStopInfRepeat()
				ClearData(name + "Idx")
			}
		}
		catch (err){
			_script = old								// T-91
			throw err
		}
		_script = old
	}

	function TOwner(name, suffix){
	/* T-211: waypoint messages relay under "On<msg>", so their T timers and per-frame repeats are "On<msg>T…". */
		local owner = base.TOwner(name, suffix)
		if (owner == null && ::endswith(name, suffix) && IsWaypointName(name.slice(0, -suffix.len())))
			owner = name.slice(0, -suffix.len())
		return owner
	}

	function DRelayMessages(OnOff, DN = null, data = null, data2 = null, data3 = null){
	/* Under "On<msg>" (immediately from OnMessage, or later from a T delay/repeat, T-211) the targets
		and messages are worked out here, so every path relays to the same objects. */
		if (!IsWaypointName(_script))
			return base.DRelayMessages(OnOff, DN, data, data2, data3)
		if (!DN) DN = userparams()
		local mssg = _script.slice(2), leave = OnOff == "Off", idx = data
		if (idx == null && IsDataSet(_script + "Idx"))				// a delayed relay: the index stored by OnMessage ...
			idx = GetData(_script + "Idx")
		if (idx == null){											// ... or the name's number
			local i = mssg.len()
			while (i > 0 && mssg[i - 1] >= '0' && mssg[i - 1] <= '9') i--
			if (i < mssg.len()) idx = mssg.slice(i).tointeger()
		}
		local targets = WaypointTargets(mssg, leave, idx, DN)
		if (!targets.len())
			return
		local tkey = _script + "Target", mkey = _script + "T" + OnOff	// T-215: the key the base reads for this direction
		local backup = (tkey in DN)? DN[tkey] : null, mbackup = (mkey in DN)? DN[mkey] : null
		DN[tkey] <- targets 										// In case off default ScriptParams this does not exist but have to overwrite.
		DN[mkey] <- DGetParamRaw(mkey, DGetParamRaw(typeof this + "T" + OnOff, "Turn" + OnOff, DN), DN)	// raw, analysed by the base
		local result, failed = false, err = null
		try
			result = base.DRelayMessages(OnOff, DN, data, data2, data3)
		catch (e){
			failed = true; err = e									// T-91: restore the cached Design Note first.
		}
		if (backup != null) DN[tkey] = backup; else delete DN[tkey]
		if (mbackup != null) DN[mkey] = mbackup; else delete DN[mkey]
		if (failed)
			throw err
		return result
	}

	function OnMessage(){
		local mssg = message().message
		if (::startswith(mssg, "Leaving") || ::startswith(mssg,"Reached") || mssg == "Canceled"){
			local leave = message().data2
			local DN 	= userparams()
			if (WaypointTargets(mssg, leave, message().data, DN).len()){	// nothing to relay: no T gates either (as before)
				SourceObj	 = message().data3				// Needs to be set manually.
				if (message().data != null && ("On" + mssg + "TDelay") in DN)
					SetData("On" + mssg + "Idx", message().data)	// for a delayed relay: Canceled/ReachedEndpoint have no number in the name
				_script 	= "On"+ mssg
				local failed = false, err = null
				try
					TriggerMessages(!leave, DN, message().data, message().data2, SourceObj)	// leave = 1 => Off, 0=>On
				catch (e){
					failed = true; err = e					// T-91: restore the name first.
				}
				_script 	= GetClassName()				// Always reset.
				if (failed)
					throw err
			}
		}
		base.OnMessage()
	}
	
	function IsCycleRide(){
	/* CycleMode needs a closing TPath link from the last point back to the first. */
		return DGetParam(_script + "CycleMode") && ::Link.AnyExist("TPath", Path.top(), Path[0])
	}
	
	function ForwardWaypoint(){
	/* T-275: DoOn calls OnMovingTerrainWaypoint too - forwarding its TurnOn would run it a second time. */
		if (message().message == "MovingTerrainWaypoint")
			base.OnMessage()
	}

	function OnMovingTerrainWaypoint(){
		local index = GetData("Waypoint")+1
		if (index == Path.len())									// T-247: back at the first point, via the closing link
			index = 0
		SetData("Waypoint", index)
		SendMessage(self, "ReachedWaypoint" + index, index, FALSE, Path[index])
		# Check if end.
		if (index == Path.len() -1){
			if (!IsCycleRide()){
				DoOff(userparams(), true)
				return false		// T-276: DoOff may return a timer id (last pause) - OnContinue must not restart the terrain
			}
			SendMessage(self, "ReachedEndpoint", Path.len(), TRUE, Path.top())	// next round: carry on like at any waypoint
		}
		SetNextTarget(Path[index])
		local next_link = Link.GetOne("TPath", Path[index])
		local speed 	= LinkTools.LinkGetData(next_link, "Speed")
		if (speed <= 0){
			Property.Set(self,"MovingTerrain","active",FALSE);
			if (speed == 0)
				SetData("Jump",Path[(index + 1) % Path.len()])
			else
				LinkTools.LinkSetData(next_link, "Speed", -speed)
			ForwardWaypoint()
			return false			// Stops
		}
		SendMessage(self, "LeavingWaypoint"+index, index, TRUE, Path[index])
		ForwardWaypoint()
		return true					// Does continue.
	}
	
	function OnContinue(){
		if (!Property.Get(self,"MovingTerrain","active")){			// TurnOn is received midway
			local i = GetData("Waypoint")
			SendMessage(self, "LeavingWaypoint" + i, i, TRUE, Path[i])	// as in OnMovingTerrainWaypoint (the arguments were shifted: data was FALSE)
		}
		if (IsDataSet("Jump")){
			ClearData("Jump")
			Property.Set(self,"MovingTerrain","active",FALSE)
			local destlink = Link.GetOne("TPathNext", self)
			local nextobj = LinkDest(destlink)
			Object.Teleport(self, vector(), vector(), nextobj)
			Link.Destroy(destlink)
			if (!IsDataSet("Waypoint"))
				return
			local after = GetData("Waypoint")+2
			if (after >= Path.len() && IsCycleRide())
				after %= Path.len()
			if (after < Path.len())									// else the jump went to the last point: DoOff relinks
				Link.Create("TPathNext", self, Path[after])
			if (!OnMovingTerrainWaypoint())
				return												// Pause or end
		}
		Property.Set(self,"MovingTerrain","active", TRUE);
	}
	
	function LockPlayer(lock){
	/* T-233: NewDark 1.28+ Camera.LockMovement keeps the player from walking off while the camera rides. Opt-in
		(kDDirectorLockMovement) until DromEd confirms what it locks. Not with Freelook or AllowCancel=2, where the player
		is meant to look or cancel. "MoveLocked" remembers our own lock: the unlock releases only that one, even if the
		switch or the Design Note changed in between. */
		if (!::DScript.HasEngine("Camera.LockMovement"))
			return
		if (!lock){
			if (IsDataSet("MoveLocked")){
				ClearData("MoveLocked")
				::Camera.LockMovement(false)
			}
			return
		}
		if (!::getconsttable().kDDirectorLockMovement || DGetParam(_script + "Freelook", false) || DGetParam(_script + "AllowCancel") == 2)
			return
		SetData("MoveLocked", true)
		::Camera.LockMovement(true)
	}

	function OnBeginScript(){
		ending = false
		local DN = userparams()
		if (IsDataSet("Waypoint")){
			if (IsDataSet("MoveLocked"))
				LockPlayer(true)										// T-233: a save may not keep the lock
			GetPath()
			if (!DGetParam(_script + "FixedTime", true, DN) && !DGetParam(_script + "Freelook", false, DN))	// Else handled via base timer, or a Freelook ride (no updates). T-244: the default is FixedTime (DoOn); a missing key re-registered a timer ride per frame and threw on a null database
				::DHandler.PerFrame_ReRegister(this, 1)
		}
		DN[_script + "AutoOff"] <- false
		if (_script == GetClassName()){									// T-211: re-register per-frame waypoint T repeats after a load
			if (::IsEditor())
				ReportWrongTKeys(DN)									// T-215: once per load, not per copy
			try {
				foreach (name in WaypointRepeatNames(DN)){
					local delay = DGetParam(name + "TDelay", null, DN)
					if (IsDataSet(name + "TInfRepeat") && typeof delay == "string" && delay.find("F") != null){
						_script = name + "T"
						::DHandler.PerFrame_ReRegister(this, delay.slice(0, delay.find("F")).tointeger())
					}
				}
			}
			catch (err){
				_script = GetClassName()								// T-91
				throw err
			}
			_script = GetClassName()
		}
		if (RepeatForCopies(::callee())){
			base.OnBeginScript() 										// Active is integer so base should ignore this.
		}
	}
	
	function OnCameraDetach(){
		if (ending)
			return
		if (IsDataSet("Waypoint")){
			if (DGetParam(_script + "AllowCancel") != 2){
				if (DGetParam(GetClassName() + "Freelook", false))
					Camera.DynamicAttach(self)
				else Camera.StaticAttach(self)
			}
			else DoOff(userparams(), false)
		}
		base.OnMessage()
	}
	
	function OnTimer(){
		if (message().name == "EndReached")
			DoOff(userparams(), true)
		base.OnTimer()
	}
	
	function OnDarkGameModeChange(){
		if (message().resuming && IsDataSet("Waypoint") && DGetParam(_script + "AllowCancel")){
			DoOff(userparams(), false)
		}
		if (RepeatForCopies(::callee()))
			base.OnMessage()
	}
	
# 	|-- On / Off --|
	function DoOn(DN = null){	
		if (IsDataSet("Waypoint"))
			return OnContinue()

		StopWaypointRepeats(DN)									// T-211: a new ride ends the last ride's ReachedEndpoint/Canceled repeats
		GetPath()
		if (DGetParam(_script + "Freelook", false)){
			Camera.DynamicAttach(self)
			SetData("Waypoint", -1)
		}
		else
		{
			Camera.StaticAttach(self)
			if (DGetParam(_script + "FixedTime", true)){	// T-66: branch was forced with true|| - per-frame path now reachable via FixedTime=0; default keeps the shipped fixed-time behavior.
				DN[_script + "Interval"] <- 1.0/30			// Slow it down to ~0,033 seconds.
				base.DoOn(DN)
				SetData("Waypoint", -1)
			}
			else 
			{
				SetData("Waypoint", -1)
				SetData("Active", -1)					// keeps base.DoOn from registering its own Interval
				::DHandler.PerFrame_Register(this, 1)
				base.DoOn(DN)
			}
		}
		# HACK Player
		LockPlayer(true)
		Quest.Set("HIDE_UI_ELEMENTS",255)
		Link.Create("Contains",::PlayerID, -1)							// #HACK this disables the inventory by invalid item.
		if (!Property.Possessed(self,"CameraOverlay")){					// If a custom overlay is present use it.
			::Property.Set(self,"CameraOverlay","Alpha",0)
		}
		if (OnMovingTerrainWaypoint())									// Or halt at start?
			Property.Set(self,"MovingTerrain","active",TRUE)
	}

	function RestorePlayer(){
	/* Gives the player back what the ride took. Shared by DoOff and OnEndScript. */
		LockPlayer(false)								// T-233
		Quest.Delete("HIDE_UI_ELEMENTS")
		::Camera.ForceCameraReturn()
		::Link.Destroy(::Link.GetOne("Contains",::PlayerID, -1))
	}

	function OnEndScript(){
	/* T-245: a director destroyed mid-ride gets no DoOff. Also sent when the mission or game mode ends. */
		if (IsDataSet("Waypoint")){
			ending = true								// ForceCameraReturn may send CameraDetach synchronously
			RestorePlayer()
		}
		base.OnEndScript()
	}

	function DoOff(DN = null, notcanceled = false){
		::Property.Set(self,"MovingTerrain","active",FALSE)
		// Some last delay?
		ClearData("Jump")
		if (!Path)										// TurnOff before any TurnOn: nothing to tear down (Path is only built in GetPath).
			return
		// If the last link has a pause set do it manually.
		if (!IsDataSet("ReachedEnd")){
			local lastpause = LinkTools.LinkGetData(Link.GetOne("~TPath",Path.top()),"Pause (ms)")
			if (lastpause && notcanceled){ 
				SetData("ReachedEnd")
				return SetOneShotTimer("EndReached", lastpause / 1000)
			}
		}
		else ClearData("ReachedEnd")
		StopWaypointRepeats(DN)						// T-211: the ride is over; ReachedEndpoint/Canceled below may start their own
		ClearData("Active")							// ends the pan timer chain
		if (notcanceled)
			SendMessage(self, "ReachedEndpoint", ClearData("Waypoint"), TRUE, Path.top())
		else 
		{
			SendMessage(self, "Canceled", GetData("Waypoint"), null, Path[ClearData("Waypoint")])
		}
		Link.Destroy(Link.GetOne("TPathNext", self))
		Object.Teleport(self, vector(), vector(), Path[0])
		Link.Create("TPathNext",self,Path[1])
		
		Path = null									// Free memory
		# End Terrain stuff
		::DHandler.PerFrame_DeRegister(this)
		
		RestorePlayer()
		local pos = DGetParam(_script + "PlayerEndPos")
		local rot = DGetParam(_script + "PlayerEndRot")
		if (pos){
			if (typeof pos != "vector"){
				if (rot && typeof rot != "vector")
					DObjectFaceTarget.ObjectFaceTarget(pos, rot)
				::Object.Teleport(::PlayerID, vector(), vector(), pos)		// Teleport to an object.
			}
			else
				::Object.Teleport(::PlayerID, pos, rot)						// Add custom location, rot.
		} else if (rot){
			if (typeof rot != "vector"){
				::DObjectFaceTarget.ObjectFaceTarget(::PlayerID, rot)
			}
			else
				::DScript.SetFacingForced(::PlayerID, rot)
		}
	}
	
	function OnTest(){
		DoOn(userparams())
	}
}