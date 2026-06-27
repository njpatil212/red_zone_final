import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:safe_zone/screens/NoBackGesture.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/contact_model.dart';
import '../providers/contact_provider.dart';
import '../widgets/custom_snackbar.dart';

class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key});

  @override
  State<EmergencyContactsScreen> createState() => _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  @override
  void initState() {
    super.initState();
    // Initialize contacts when screen loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ContactProvider>(context, listen: false).initializeContacts();
    });
  }

  @override
  Widget build(BuildContext context) {
    return NoBackGesture(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Emergency Contacts'),
          leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              Navigator.of(context).pop(); // This will work
            },
          ),
        ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                Provider.of<ContactProvider>(context, listen: false).refreshContacts();
              },
            ),
          ],
        ),
        body: Consumer<ContactProvider>(
          builder: (context, contactProvider, child) {
            if (contactProvider.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }
      
            if (contactProvider.error != null) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 64, color: Colors.red),
                    const SizedBox(height: 16),
                    Text(
                      'Error loading contacts',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(contactProvider.error!),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        contactProvider.refreshContacts();
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            }
      
            return RefreshIndicator(
              onRefresh: () => contactProvider.refreshContacts(),
              child: ListView(
                padding: const EdgeInsets.all(15),
                children: [
                  // Quick Call Section
                  if (contactProvider.emergencyContacts.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Colors.red, Colors.redAccent],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'Quick Emergency Call',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 15),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: contactProvider.quickEmergencyContacts
                                .take(3)
                                .map((contact) => _buildQuickCallButton(
                                      _getIconForService(contact.name ?? ''),
                                      contact.name,
                                      contact.phone,
                                    ))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
      
                  const SizedBox(height: 25),
      
                  // Emergency Services Section
                  if (contactProvider.emergencyContacts.isNotEmpty) ...[
                    const Text(
                      'Emergency Services',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...contactProvider.emergencyContacts
                        .map((contact) => _buildContactCard(contact, isEmergency: true)),
                    const SizedBox(height: 25),
                  ],
      
                  // Personal Emergency Contacts Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Personal Contacts',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _showAddContactDialog(isEmergency: false),
                        icon: const Icon(Icons.add),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
      
                  if (contactProvider.personalContacts.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.people_outline, size: 48, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(
                            'No personal contacts yet',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey[600],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Add your personal emergency contacts for quick access',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[500],
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 50,
                            width: 120,
                            child: ElevatedButton.icon(
                              onPressed: () => _showAddContactDialog(isEmergency: false),
                              icon: const Icon(Icons.add),
                              label: const Text('Add Contact'),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...contactProvider.personalContacts
                        .map((contact) => _buildContactCard(contact, isEmergency: false)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickCallButton(IconData icon, String label, String number) {
    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: Icon(icon, color: Colors.white, size: 30),
            onPressed: () {
              _makeCall(label, number);
            },
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildContactCard(ContactModel contact, {required bool isEmergency}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isEmergency
              ? Colors.red.withValues(alpha: 0.1)
              : const Color(0xFF2196F3).withValues(alpha: 0.1),
          child: Icon(
            isEmergency ? Icons.shield : Icons.person,
            color: isEmergency ? Colors.red : const Color(0xFF2196F3),
          ),
        ),
        title: Text(
          contact.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(contact.phone),
            Text(
              isEmergency ? contact.service ?? '' : contact.relation ?? '',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.call, color: Colors.green),
              onPressed: () {
                _makeCall(contact.name, contact.phone);
              },
            ),
            if (!isEmergency) ...[
              IconButton(
                icon: const Icon(Icons.edit, color: Colors.blue),
                onPressed: () {
                  _showEditContactDialog(contact);
                },
              ),
              IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () {
                  _deleteContact(contact);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  IconData _getIconForService(String service) {
    switch (service.toLowerCase()) {
      case 'police':
        return Icons.local_police;
      case 'fire':
        return Icons.local_fire_department;
      case 'ambulance':
        return Icons.local_hospital;
      default:
        return Icons.emergency;
    }
  }

  void _makeCall(String name, String number) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Call $name'),
        content: Text('Do you want to call $number?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              CustomSnackBar.success(
                context,
                'Calling $name at $number...',
              );
              
              // Implement actual phone call using url_launcher
              final Uri phoneUri = Uri(scheme: 'tel', path: number);
              
              try {
                // Check if the device can make phone calls
                if (await canLaunchUrl(phoneUri)) {
                  // Launch the phone dialer
                  await launchUrl(
                    phoneUri,
                    mode: LaunchMode.externalApplication,
                  );
                } else {
                  CustomSnackBar.error(
                    context,
                    'Could not launch phone dialer. Please check your device settings.',
                  );
                }
              } catch (e) {
                CustomSnackBar.error(
                  context,
                  'Error launching phone dialer: $e',
                );
              }
            },
            child: const Text('Call'),
          ),
        ],
      ),
    );
  }

  void _showAddContactDialog({required bool isEmergency}) {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final detailController = TextEditingController();
    final contactProvider = Provider.of<ContactProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEmergency ? 'Add Emergency Contact' : 'Add Personal Contact'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Name',
                  prefixIcon: const Icon(Icons.person),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: const Icon(Icons.phone),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: detailController,
                decoration: InputDecoration(
                  labelText: isEmergency ? 'Service' : 'Relation',
                  prefixIcon: Icon(isEmergency ? Icons.shield : Icons.family_restroom),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty && phoneController.text.isNotEmpty) {
                final contact = isEmergency
                    ? ContactModel.emergency(
                        name: nameController.text,
                        phone: phoneController.text,
                        service: detailController.text.isEmpty ? 'Emergency Service' : detailController.text,
                      )
                    : ContactModel.personal(
                        name: nameController.text,
                        phone: phoneController.text,
                        relation: detailController.text.isEmpty ? 'Contact' : detailController.text,
                      );

                bool success = isEmergency
                    ? await contactProvider.addEmergencyContact(contact)
                    : await contactProvider.addPersonalContact(contact);

                if (success) {
                  Navigator.pop(context);
                  CustomSnackBar.success(
                    context,
                    'Contact added successfully!',
                  );
                } else {
                  CustomSnackBar.error(
                    context,
                    contactProvider.error ?? 'Failed to add contact',
                  );
                }
              } else {
                CustomSnackBar.warning(
                  context,
                  'Please fill in all required fields',
                );
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showEditContactDialog(ContactModel contact) {
    final nameController = TextEditingController(text: contact.name);
    final phoneController = TextEditingController(text: contact.phone);
    final detailController = TextEditingController(
      text: contact.isEmergency ? contact.service : contact.relation,
    );
    final contactProvider = Provider.of<ContactProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Contact'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Name',
                  prefixIcon: const Icon(Icons.person),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: const Icon(Icons.phone),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: detailController,
                decoration: InputDecoration(
                  labelText: contact.isEmergency ? 'Service' : 'Relation',
                  prefixIcon: Icon(contact.isEmergency ? Icons.shield : Icons.family_restroom),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final updatedContact = contact.isEmergency
                  ? contact.copyWith(
                      name: nameController.text,
                      phone: phoneController.text,
                      service: detailController.text,
                    )
                  : contact.copyWith(
                      name: nameController.text,
                      phone: phoneController.text,
                      relation: detailController.text,
                    );

              bool success = contact.isEmergency
                  ? await contactProvider.updateEmergencyContact(updatedContact)
                  : await contactProvider.updatePersonalContact(updatedContact);

              if (success) {
                Navigator.pop(context);
                CustomSnackBar.success(
                  context,
                  'Contact updated successfully!',
                );
              } else {
                CustomSnackBar.error(
                  context,
                  contactProvider.error ?? 'Failed to update contact',
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _deleteContact(ContactModel contact) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Contact'),
        content: Text('Are you sure you want to delete ${contact.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final contactProvider = Provider.of<ContactProvider>(context, listen: false);
              bool success = contact.isEmergency
                  ? await contactProvider.deleteEmergencyContact(contact.id!)
                  : await contactProvider.deletePersonalContact(contact.id!);

              if (success) {
                Navigator.pop(context);
                CustomSnackBar.error(
                  context,
                  'Contact deleted',
                );
              } else {
                CustomSnackBar.error(
                  context,
                  contactProvider.error ?? 'Failed to delete contact',
                );
              }
            },
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}