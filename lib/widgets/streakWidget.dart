import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

class streakwidget extends StatelessWidget {
  const streakwidget({
    super.key,
    required this.isDone,
    required this.streakcount,
    required this.emogipath,
    required this.text
    
  });
  final String text;
  final bool isDone;
  final int streakcount;
  final String emogipath;

  @override
  Widget build(BuildContext context) {
    return Row(
      children:[
        Text("$text " , style: TextStyle(
      fontFamily: "schibstedGrotesk",
      fontSize: 12,
      fontWeight: FontWeight.w400,
      color: isDone ? Colors.grey : null,
      ),),
      Image(image: AssetImage(emogipath), height:16),
      Text(" : $streakcount", style: TextStyle(
        fontFamily: "schibstedGrotesk",
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: isDone ? Colors.grey : null,
      ),),
      ]
    );
  }
}
