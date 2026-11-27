import 'package:flutter/material.dart';

import '../models/media.dart';
import 'instagram/instagram_tab.dart';
import 'whatsapp/whatsapp_tab.dart';
import 'widgets/brand_logo.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static const Key instagramTabKey = Key('tab-instagram');
  static const Key whatsappTabKey = Key('tab-whatsapp');

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Media Saver',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          bottom: const TabBar(
            tabs: [
              Tab(
                key: instagramTabKey,
                icon: BrandLogo(MediaSource.instagram),
                text: 'Instagram',
              ),
              Tab(
                key: whatsappTabKey,
                icon: BrandLogo(MediaSource.whatsapp),
                text: 'WhatsApp',
              ),
            ],
          ),
        ),
        body: const SafeArea(
          top: false,
          child: TabBarView(
            children: [InstagramTab(tabIndex: 0), WhatsAppTab()],
          ),
        ),
      ),
    );
  }
}
