NOTES:

When setting up model in blender ensure cameras are named ,BonnetCam, CockpitCam and FarCam.  
Lights and Cameras that are set in Blender will export to .glb ensure to include Selected Objects, Cameras and Punctual Lights.


Remember to remove any dev assets and to uncomment "assets/dev/" in .gitignore before any build

see todo.txt


SCENE STRUCTURE:
    
    cars/  // setup cars are saved to this folder
    player/ //fps player scene 
    tracks/ // the actual race levels 
    ui/ // ui & hud scenes are sved here 
