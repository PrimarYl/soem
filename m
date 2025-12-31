<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>GMod Web Sandbox</title>
    <script src="https://cdn.tailwindcss.com"></script>
    <style>
        body { margin: 0; overflow: hidden; font-family: 'Arial', sans-serif; }
        canvas { display: block; }
        #crosshair {
            position: absolute; top: 50%; left: 50%;
            transform: translate(-50%, -50%);
            width: 10px; height: 10px;
            border: 2px solid rgba(255,255,255,0.8);
            border-radius: 50%;
            pointer-events: none;
        }
        .gmod-panel { background: rgba(0, 0, 0, 0.5); border: 2px solid rgba(255, 255, 255, 0.1); }
        #inventory { display: none; }
    </style>
</head>
<body>

    <div id="hud" class="fixed inset-0 pointer-events-none p-6 flex flex-col justify-between select-none">
        <div class="flex justify-between items-start">
            <div></div> <div class="w-64 gmod-panel p-3 rounded text-white font-bold italic">
                <div class="mb-2 flex items-center">
                    <span class="mr-2">HEALTH</span>
                    <div class="flex-1 bg-red-900 h-4 border border-red-400">
                        <div id="hp-bar" class="bg-red-500 h-full w-full"></div>
                    </div>
                    <span class="ml-2 text-xl">100</span>
                </div>
                <div class="flex items-center">
                    <span class="mr-2">ARMOR</span>
                    <div class="flex-1 bg-blue-900 h-4 border border-blue-400">
                        <div id="armor-bar" class="bg-blue-400 h-full w-0"></div>
                    </div>
                    <span class="ml-2 text-xl">0</span>
                </div>
            </div>
        </div>

        <div id="crosshair"></div>

        <div class="flex justify-between items-end">
            <div class="gmod-panel p-2 rounded text-blue-300 font-mono text-lg uppercase">
                Tool: <span id="tool-name" class="text-white">Physgun</span>
            </div>
            <div class="text-white text-xs opacity-50">TAB: Scoreboard | Q: Spawn Menu</div>
        </div>
    </div>

    <div id="inventory" class="fixed inset-0 bg-black/60 backdrop-blur-sm flex items-center justify-center p-10 z-50">
        <div class="bg-[#242424] w-full max-w-4xl h-3/4 border-2 border-white/20 flex flex-col">
            <div class="p-4 border-b border-white/10 flex justify-between bg-white/5">
                <h2 class="text-white font-bold uppercase tracking-widest">Spawn Menu</h2>
                <button onclick="toggleMenu()" class="text-white hover:text-red-500">✕</button>
            </div>
            <div class="flex flex-1 overflow-hidden">
                <div class="w-48 bg-black/20 p-4 border-r border-white/10 space-y-2">
                    <button class="w-full text-left text-blue-400 font-bold p-2 bg-white/5 rounded">Props</button>
                    <button class="w-full text-left text-gray-400 p-2 hover:bg-white/5">Entities</button>
                    <button class="w-full text-left text-gray-400 p-2 hover:bg-white/5">Weapons</button>
                </div>
                <div id="item-grid" class="flex-1 p-6 grid grid-cols-4 gap-4 overflow-y-auto content-start">
                    </div>
            </div>
        </div>
    </div>

    <div id="overlay" class="fixed inset-0 bg-black bg-opacity-80 flex flex-col items-center justify-center text-white z-[100]">
        <h1 class="text-4xl font-bold mb-4">GM_FLATGRASS JS</h1>
        <p class="mb-2">WASD - Move | Space - Jump | Shift - Sprint</p>
        <p class="mb-2">Left Click - Grab/Hold | Right Click - Delete</p>
        <p class="mb-6 text-blue-400 font-bold">Press ENTER to Start</p>
    </div>

    <script type="importmap">
        {
            "imports": {
                "three": "https://unpkg.com/three@0.160.0/build/three.module.js",
                "cannon": "https://unpkg.com/cannon-es@0.20.0/dist/cannon-es.js"
            }
        }
    </script>

    <script type="module">
        import * as THREE from 'three';
        import * as CANNON from 'cannon';

        // --- Configuration ---
        const props = [
            { name: 'Crate', size: [1, 1, 1], color: 0x8B4513 },
            { name: 'Barrel', size: [0.6, 1.2, 0.6], type: 'cylinder', color: 0x333333 },
            { name: 'Ramp', size: [2, 0.5, 4], color: 0x666666 },
            { name: 'Sphere', size: [0.5], type: 'sphere', color: 0x2196F3 }
        ];

        let scene, camera, renderer, world, playerBody, controls;
        let moveForward = false, moveBackward = false, moveLeft = false, moveRight = false, canJump = false;
        const velocity = new THREE.Vector3();
        const direction = new THREE.Vector3();
        
        // Physics Grabbing
        let grabbedBody = null;
        let grabJoint = null;
        let mouseConstraint = null;
        const raycaster = new THREE.Raycaster();
        const pointer = new THREE.Vector2(0, 0); // Center screen
        let physBeam;

        // --- Initialization ---
        function init() {
            // Scene Setup
            scene = new THREE.Scene();
            scene.background = new THREE.Color(0x87CEEB);
            scene.fog = new THREE.Fog(0x87CEEB, 0, 500);

            // Camera
            camera = new THREE.PerspectiveCamera(75, window.innerWidth / window.innerHeight, 0.1, 1000);
            camera.position.y = 1.6; // Eye level

            // Renderer
            renderer = new THREE.WebGLRenderer({ antialias: true });
            renderer.setSize(window.innerWidth, window.innerHeight);
            renderer.shadowMap.enabled = true;
            document.body.appendChild(renderer.domElement);

            // Physics World
            world = new CANNON.World();
            world.gravity.set(0, -9.82, 0);

            // Lighting
            const ambient = new THREE.HemisphereLight(0xffffff, 0x444444, 1.0);
            scene.add(ambient);
            const sun = new THREE.DirectionalLight(0xffffff, 1.5);
            sun.position.set(50, 100, 50);
            sun.castShadow = true;
            scene.add(sun);

            createFlatgrass();
            setupPlayerPhysics();
            setupControls();
            setupBeam();
            populateMenu();

            window.addEventListener('resize', onWindowResize);
            animate();
        }

        // --- Map Creation ---
        function createFlatgrass() {
            // Ground Mesh
            const size = 1000;
            const geometry = new THREE.PlaneGeometry(size, size);
            
            // Checkerboard texture logic
            const canvas = document.createElement('canvas');
            canvas.width = 128; canvas.height = 128;
            const ctx = canvas.getContext('2d');
            ctx.fillStyle = '#4CAF50'; ctx.fillRect(0,0,128,128);
            ctx.fillStyle = '#45a049'; ctx.fillRect(0,0,64,64); ctx.fillRect(64,64,64,64);
            const texture = new THREE.CanvasTexture(canvas);
            texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
            texture.repeat.set(size/2, size/2);

            const material = new THREE.MeshPhongMaterial({ map: texture });
            const ground = new THREE.Mesh(geometry, material);
            ground.rotation.x = -Math.PI / 2;
            ground.receiveShadow = true;
            scene.add(ground);

            // Ground Physics
            const groundBody = new CANNON.Body({ mass: 0, shape: new CANNON.Plane() });
            groundBody.quaternion.setFromEuler(-Math.PI / 2, 0, 0);
            world.addBody(groundBody);

            // Center Spawn Pad
            const padGeom = new THREE.BoxGeometry(20, 0.2, 20);
            const padMat = new THREE.MeshPhongMaterial({ color: 0x888888 });
            const pad = new THREE.Mesh(padGeom, padMat);
            pad.position.y = 0.05;
            pad.receiveShadow = true;
            scene.add(pad);
        }

        // --- Physics Objects ---
        function spawnObject(typeIndex) {
            const data = props[typeIndex];
            let shape, meshGeom;

            if(data.type === 'sphere') {
                shape = new CANNON.Sphere(data.size[0]);
                meshGeom = new THREE.SphereGeometry(data.size[0], 32, 32);
            } else if (data.type === 'cylinder') {
                shape = new CANNON.Cylinder(data.size[0], data.size[0], data.size[1], 16);
                meshGeom = new THREE.CylinderGeometry(data.size[0], data.size[0], data.size[1], 16);
            } else {
                shape = new CANNON.Box(new CANNON.Vec3(data.size[0]/2, data.size[1]/2, data.size[2]/2));
                meshGeom = new THREE.BoxGeometry(...data.size);
            }

            const body = new CANNON.Body({ mass: 5, shape: shape });
            // Spawn 3 units in front of player
            const spawnPos = new THREE.Vector3(0, 0, -3).applyQuaternion(camera.quaternion).add(camera.position);
            body.position.set(spawnPos.x, spawnPos.y, spawnPos.z);
            world.addBody(body);

            const mesh = new THREE.Mesh(meshGeom, new THREE.MeshPhongMaterial({ color: data.color }));
            mesh.castShadow = true;
            mesh.receiveShadow = true;
            mesh.userData.physicsBody = body;
            scene.add(mesh);
        }

        // --- Interaction Logic ---
        function setupBeam() {
            const material = new THREE.LineBasicMaterial({ color: 0x00ffff, linewidth: 2 });
            const geometry = new THREE.BufferGeometry().setFromPoints([new THREE.Vector3(), new THREE.Vector3()]);
            physBeam = new THREE.Line(geometry, material);
            physBeam.visible = false;
            scene.add(physBeam);
        }

        function handleInteraction(isDown, isRight) {
            if (isRight) {
                // Delete logic
                raycaster.setFromCamera(pointer, camera);
                const intersects = raycaster.intersectObjects(scene.children);
                if(intersects.length > 0 && intersects[0].object.userData.physicsBody) {
                    const obj = intersects[0].object;
                    world.removeBody(obj.userData.physicsBody);
                    scene.remove(obj);
                }
                return;
            }

            if (isDown) {
                raycaster.setFromCamera(pointer, camera);
                const intersects = raycaster.intersectObjects(scene.children);
                if(intersects.length > 0 && intersects[0].object.userData.physicsBody) {
                    grabbedBody = intersects[0].object.userData.physicsBody;
                    grabbedBody.angularDamping = 0.9;
                }
            } else {
                grabbedBody = null;
                physBeam.visible = false;
            }
        }

        // --- Player & Loop ---
        function setupPlayerPhysics() {
            playerBody = new CANNON.Body({ mass: 70, shape: new CANNON.Sphere(0.8), fixedRotation: true });
            playerBody.position.set(0, 5, 0);
            world.addBody(playerBody);
        }

        function animate() {
            requestAnimationFrame(animate);
            const timeStep = 1/60;
            world.step(timeStep);

            // Sync Meshes
            scene.children.forEach(child => {
                if(child.userData.physicsBody) {
                    child.position.copy(child.userData.physicsBody.position);
                    child.quaternion.copy(child.userData.physicsBody.quaternion);
                }
            });

            // Physgun Holding
            if (grabbedBody) {
                const targetPos = new THREE.Vector3(0, 0, -5).applyQuaternion(camera.quaternion).add(camera.position);
                const lerpFactor = 0.1;
                grabbedBody.velocity.set(
                    (targetPos.x - grabbedBody.position.x) * 10,
                    (targetPos.y - grabbedBody.position.y) * 10,
                    (targetPos.z - grabbedBody.position.z) * 10
                );

                // Update Beam
                physBeam.visible = true;
                const positions = physBeam.geometry.attributes.position.array;
                const handPos = new THREE.Vector3(0.3, -0.3, -0.5).applyQuaternion(camera.quaternion).add(camera.position);
                positions[0] = handPos.x; positions[1] = handPos.y; positions[2] = handPos.z;
                positions[3] = grabbedBody.position.x; positions[4] = grabbedBody.position.y; positions[5] = grabbedBody.position.z;
                physBeam.geometry.attributes.position.needsUpdate = true;
            }

            updateMovement();
            renderer.render(scene, camera);
        }

        // --- Boilerplate & UI ---
        function updateMovement() {
            if (!controls || !controls.isLocked) return;
            
            // Simplified Movement
            const speed = 0.15;
            direction.z = Number(moveForward) - Number(moveBackward);
            direction.x = Number(moveRight) - Number(moveLeft);
            direction.normalize();

            const camEuler = new THREE.Euler(0, camera.rotation.y, 0, 'YXZ');
            const moveVec = new THREE.Vector3(direction.x, 0, -direction.z).applyEuler(camEuler);
            
            playerBody.position.x += moveVec.x * speed;
            playerBody.position.z += moveVec.z * speed;
            camera.position.copy(playerBody.position);
            camera.position.y += 0.8;
        }

        function setupControls() {
            document.addEventListener('keydown', (e) => {
                if(e.code === 'Enter') { 
                    document.getElementById('overlay').style.display = 'none';
                    renderer.domElement.requestPointerLock();
                    controls = { isLocked: true };
                }
                if(e.code === 'KeyW') moveForward = true;
                if(e.code === 'KeyS') moveBackward = true;
                if(e.code === 'KeyA') moveLeft = true;
                if(e.code === 'KeyD') moveRight = true;
                if(e.code === 'KeyQ') toggleMenu();
            });
            document.addEventListener('keyup', (e) => {
                if(e.code === 'KeyW') moveForward = false;
                if(e.code === 'KeyS') moveBackward = false;
                if(e.code === 'KeyA') moveLeft = false;
                if(e.code === 'KeyD') moveRight = false;
            });
            window.addEventListener('mousedown', (e) => {
                if(document.pointerLockElement) handleInteraction(true, e.button === 2);
            });
            window.addEventListener('mouseup', () => handleInteraction(false, false));
            
            window.addEventListener('mousemove', (e) => {
                if(document.pointerLockElement) {
                    camera.rotation.y -= e.movementX * 0.002;
                    camera.rotation.x -= e.movementY * 0.002;
                    camera.rotation.x = Math.max(-Math.PI/2, Math.min(Math.PI/2, camera.rotation.x));
                }
            });
        }

        function populateMenu() {
            const grid = document.getElementById('item-grid');
            props.forEach((p, i) => {
                const btn = document.createElement('button');
                btn.className = "bg-white/10 hover:bg-white/20 aspect-square flex flex-col items-center justify-center border border-white/5 rounded text-white text-xs p-2 transition";
                btn.innerHTML = `<div class="w-12 h-12 mb-2" style="background:${'#'+Math.floor(p.color).toString(16)}"></div>${p.name}`;
                btn.onclick = () => { spawnObject(i); toggleMenu(); };
                grid.appendChild(btn);
            });
        }

        window.toggleMenu = function() {
            const inv = document.getElementById('inventory');
            const isVisible = inv.style.display === 'flex';
            inv.style.display = isVisible ? 'none' : 'flex';
            if (!isVisible) document.exitPointerLock();
            else renderer.domElement.requestPointerLock();
        }

        function onWindowResize() {
            camera.aspect = window.innerWidth / window.innerHeight;
            camera.updateProjectionMatrix();
            renderer.setSize(window.innerWidth, window.innerHeight);
        }

        init();
    </script>
</body>
</html>
