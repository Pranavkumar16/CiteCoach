const fs=require('fs'),{Resvg}=require('@resvg/resvg-js');
const svg=fs.readFileSync('assets/icons/thinkly.svg','utf8');
function draw(file,size){fs.writeFileSync(file,new Resvg(svg,{fitTo:{mode:'width',value:size}}).render().asPng())}
for(const name of ['app_icon.png','app_icon_foreground.png'])draw('assets/icons/'+name,1024);
for(const [name,size] of Object.entries({mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192})){
 draw('android/app/src/main/res/mipmap-'+name+'/ic_launcher.png',size);
 draw('android/app/src/main/res/drawable-'+name+'/ic_launcher_foreground.png',size*2.25);
}
const apple='ios/Runner/Assets.xcassets/AppIcon.appiconset/';
for(const file of fs.readdirSync(apple)){
 const parts=file.match(/App-(\d+(?:\.\d+)?)x.+@(\d)x.png/);
 if(parts)draw(apple+file,Math.round(Number(parts[1])*Number(parts[2])));
}
