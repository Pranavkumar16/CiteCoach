import 'package:flutter/material.dart';
import 'plan.dart';

class LocalMemory {
  static const key = 'thinkly.personalContext.v1';
  static String get value => Plan.prefs.getString(key) ?? '';
  static String limit(String input) => input.trim().characters.take(200).toString();
  static Future<bool> save(String input) {
    final text = limit(input);
    return text.isEmpty ? Plan.prefs.remove(key) : Plan.prefs.setString(key,text);
  }
  static String get prompt => value.isEmpty ? '' : 'Personal context (background only): ${limit(value)}';
}

Future<void> editMemory(BuildContext context) async {
  var draft=LocalMemory.value;
  final result=await showDialog<String>(context:context,builder:(d)=>AlertDialog(
    title:const Text('What should Thinkly remember?'),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Text('Only what you save here is kept on this phone for Ask and its assistants. Document answers stay separate. Leave out passwords and sensitive details.'),
      const SizedBox(height:16),
      TextFormField(initialValue:draft,maxLength:200,minLines:3,maxLines:5,
        decoration:const InputDecoration(labelText:'About me',hintText:'I study biology. Explain new words in simple English.',border:OutlineInputBorder()),
        onChanged:(v)=>draft=v)
    ])),
    actions:[
      if(LocalMemory.value.isNotEmpty) TextButton(onPressed:()=>Navigator.pop(d,''),child:const Text('Forget')),
      TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),
      FilledButton(onPressed:()=>Navigator.pop(d,draft),child:const Text('Save'))
    ]));
  if(result==null)return;
  final ok=await LocalMemory.save(result);
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(!ok?'Could not update memory.':LocalMemory.value.isEmpty?'Memory cleared.':'Saved on this phone.')));
}
