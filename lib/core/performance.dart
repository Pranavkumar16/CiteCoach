import 'dart:io';
import 'package:flutter/material.dart';

/// Session only. Never record user input, file names, or answer text.
class Performance {
  static int? launchMs, loadMs;
  static final samples = <({String mode,int first,int total,bool warm})>[];
  static ({String mode,int first,int total})? lastDocument;
  static void record(String mode,int first,int total,bool warm) {
    if(samples.length>=10) samples.removeAt(0);
    samples.add((mode:mode,first:first,total:total,warm:warm));
  }
  static void document(int total,int? first,String mode){
    lastDocument=(mode:mode,first:first??total,total:total);
  }
  static String duration(int? ms)=>ms==null?'No reading yet':ms<1000?'$ms ms':'${(ms/1000).toStringAsFixed(2)} s';
}
class PerformanceDialog extends StatelessWidget {
  const PerformanceDialog({super.key});
  @override Widget build(BuildContext context) {
    final d=Performance.lastDocument;
    final recent=Performance.samples.reversed;
    final time=Performance.duration;
    final warm=recent.where((s)=>s.warm).map((s)=>s.first).toList()..sort();
    final median=warm.isEmpty?null:((warm[warm.length~/2]+warm[(warm.length-1)~/2])/2).round();
    return AlertDialog(
      title:const Text('Offline performance'),
      content:SingleChildScrollView(child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,
        mainAxisSize:MainAxisSize.min,children:[
          Text('CPU · ${Platform.numberOfProcessors} logical cores'),
          Text('App memory · ${ProcessInfo.currentRss ~/ 1048576} MB'),
          Text('First app frame · ${time(Performance.launchMs)}'),
          Text('Model loading · ${time(Performance.loadMs)}'),
          const Divider(height:28),
          if(d!=null)...[
            Text('Last document · ${d.mode}',style:Theme.of(context).textTheme.titleSmall),
            Text('Send to first text · ${time(d.first)}'),
            Text('Total · ${time(d.total)}'),
            const Divider(height:28),
          ],
          if(recent.isEmpty)const Text('Ask a question and return here to see AI timings.'),
          if(warm.isNotEmpty)Text('Median first text with model ready · ${time(median)}'),
          for(final s in recent)Padding(padding:const EdgeInsets.only(top:12),child:Text(
            '${s.mode} · ${s.warm?"Ready":"Loading"}\nFirst text ${time(s.first)} · Total ${time(s.total)}')),
          const SizedBox(height:16),
          const Text('AI timings start when the model is requested. Only the last 10 successful runs are kept until the app closes.'),
        ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Done'))],
    );
  }
}
