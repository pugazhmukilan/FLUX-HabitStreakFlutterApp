import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:track/local_storage_repository.dart';
import 'package:track/screens/firsthabit.dart';
import 'package:track/widgets/nextbutton.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  
  @override
  
  Widget build(BuildContext context) {
    
  
    return Scaffold(
      
      body:Stack(
        children:[ 
          Positioned(
            bottom:20,
            left:20,
            child:Container(
              width:150,
              height:150,
              decoration:BoxDecoration(
                color:Colors.green.withValues(alpha: 0.5)
              )
            )
          ),
          Positioned(
            right:20,
            top:20,
            child:Container(
              width:150,
              height:150,
              decoration:BoxDecoration(
                color:Colors.green.withValues(alpha: 0.5)
              )
            )
          ),
          Positioned(child: BackdropFilter(
            filter:  ui.ImageFilter.blur(sigmaX: 80,sigmaY: 80),
          child: Container())),
          
          
          
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            
          children: [
            SizedBox(height: 60,),
            
            Padding(
              padding: const EdgeInsets.only(left:10),
              child: Image(image: Theme.of(context).brightness ==Brightness.light ?    AssetImage("assets/welcomelight.png"):AssetImage("assets/welcomedark.png"), width: 300),
            ),
            Spacer(),
          
            Center(child: NextButton(pressed:()async{

              await LocalStorageRepository.setBool("newuser", false);
  
              // 2. STOP HERE if the widget is gone
              if (!mounted) return; // ← This line prevents the crash
              
              // 3. Only reach this line if the widget is still alive
              Navigator.push(context, MaterialPageRoute(builder: (context) => FirstHabit()));
                          })),
            SizedBox(height: 30)
          ],
                  ),
        
        
        
        ]
      )
    );
  }
}

