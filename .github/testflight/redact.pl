#!/usr/bin/perl
# Copies a log from stdin to stdout with account details replaced by
# placeholders, so nothing about the Apple account reaches the public run
# log. The values to hide are read from the environment (ASC_KEY_ID,
# ASC_ISSUER_ID, APPLE_TEAM_ID), never from the command line, and are never
# printed.
use strict;
use warnings;

$| = 1;

my @values = grep { defined $_ && length $_ >= 4 }
  map { my $v = $ENV{$_}; defined $v ? ($v =~ s/^\s+|\s+$//gr) : undef }
  qw(ASC_KEY_ID ASC_ISSUER_ID APPLE_TEAM_ID);
my $exact = @values
  ? join('|', map { quotemeta } sort { length $b <=> length $a } @values)
  : undef;

while (my $line = <STDIN>) {
  # The secrets themselves, in any letter case.
  $line =~ s/$exact/<redacted>/gi if defined $exact;
  # Signing identities, which carry a person's name and the team ID.
  $line =~ s/\b((?:Apple|iPhone|iOS|Mac|Developer ID) (?:Development|Distribution|Developer|Application|Installer))\s*:\s*[^"'\n(]*(?:\([A-Z0-9]{10}\))?/$1: <identity>/g;
  # Team names in Xcode's messages.
  $line =~ s/\b([Tt]eam)\s+"[^"\n]*"/$1 "<team>"/g;
  # Any 10-character ID in brackets, the form team IDs take in messages.
  $line =~ s/\((?=[A-Z0-9]*[0-9])(?=[A-Z0-9]*[A-Z])[A-Z0-9]{10}\)/(<id>)/g;
  # Provisioning profile, issuer and request UUIDs.
  $line =~ s/\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b/<uuid>/g;
  # Device IDs (newer form) and certificate fingerprints / older device IDs.
  $line =~ s/\b[0-9a-fA-F]{8}-[0-9a-fA-F]{16}\b/<device>/g;
  $line =~ s/\b[0-9a-fA-F]{40}\b/<hex>/g;
  # Email addresses (Apple IDs).
  $line =~ s/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/<email>/g;
  # API tokens.
  $line =~ s/\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*/<token>/g;
  print $line;
}
