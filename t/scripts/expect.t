#!/usr/bin/env perl
# ex:ts=8 sw=4:
# The option-list gate for share/fuguvm/expect/
#
# Tcl reads a leading hyphen in a send argument as an option. A
# generated value, such as the root password, can start with a
# hyphen at random. The send then fails with "bad flag", and the
# install fails with it. The separator -- ends the option list, so
# every later argument is data.
#
# No test drives these scripts through an install, because an install
# needs a live console. This gate reads them instead.
#
# One path needs no guest. A dead virtio device writes "device needs
# reset" on the console, and each script must then stop at once. A
# loopback listener plays that console.

use v5.36;
use Test::More;
use FindBin qw($RealBin);
use IO::Socket::INET;
use POSIX ();

my $dir = "$RealBin/../../share/fuguvm/expect";

my @files = sort glob("$dir/*.exp");
ok( scalar @files, 'share/fuguvm/expect holds expect scripts' )
	or BAIL_OUT('no expect script to check');

# True when the option list of this argument text stays open, and
# the first data argument starts with a variable.
sub unguarded ($args) {
	my @token = split ' ', $args;

	while ( @token && $token[0] =~ /\A-/ ) {
		return 0 if $token[0] eq '--';
		shift @token;
	}

	return @token && $token[0] =~ /\A["{]?\$/ ? 1 : 0;
}

for my $path (@files) {
	my $name = $path =~ s{.*/}{}r;

	open my $fh, '<', $path or do {
		fail("$name is readable");
		next;
	};

	my @bad;
	while ( my $line = <$fh> ) {
		next if $line =~ /\A\s*#/;
		my ($args) = $line =~ /(?:\A|[^\w])(?:exp_)?send\s+(\S.*?)\s*\z/
			or next;
		push @bad, "$.: $line" if unguarded($args);
	}
	close $fh;

	is_deeply( \@bad, [],
		"$name closes the option list of every variable send" );
}

# The arguments of each script after the host and the port, for one
# architecture. The values reach no prompt: the listener writes its
# line first.
my %ARGS = (
	'autoinstall.exp' =>
		sub ($arch) { ( 'http://10.0.2.2:1/install.conf', $arch ) },
	'install.exp' => sub ($arch) { ( 'password', 'none', $arch, 'yes' ) },
);

# The cause that the one line names. The ring defect belongs to the
# arm64 kernel, so the line of an amd64 guest must not name it.
my %CAUSE = (
	amd64 => qr/"device needs reset": a virtio device of the guest stopped\r?$/m,
	arm64 =>
		qr/"device needs reset": the virtio ring defect of the arm64 kernel stopped a device\r?$/m,
);

# True when PATH holds an executable of this name.
sub on_path ($program) {
	return scalar grep { -x "$_/$program" } split /:/, $ENV{PATH} // '';
}

# Run one script against a listener that writes the line of a dead
# virtio device. Return the exit status and the output of the script.
# The alarm bounds a script that does not stop: its first timeout is
# 300 seconds.
sub drive ($script, @args) {
	my $server = IO::Socket::INET->new(
		Listen    => 1,
		LocalAddr => '127.0.0.1',
		LocalPort => 0,
	) or die "Cannot listen on the loopback address: $!\n";
	my $port = $server->sockport;

	my $console = fork // die "Cannot fork: $!\n";
	if ( !$console ) {
		my $client = $server->accept or POSIX::_exit(1);
		syswrite $client, "vio0: device needs reset\r\n";

		# Hold the console open until telnet leaves
		1 while sysread $client, my $buffer, 512;
		POSIX::_exit(0);
	}
	close $server;

	# telnet reports the closed connection on standard error
	my $pid = open my $out, '-|', 'sh', '-c', 'exec "$@" 2>&1', 'sh',
		'expect', $script, '127.0.0.1', $port, @args
		or die "Cannot run expect: $!\n";
	local $SIG{ALRM} = sub { kill 'KILL', $pid };
	alarm 30;
	my $text = do { local $/; <$out> };
	close $out;
	my $status = $? >> 8;
	alarm 0;

	kill 'TERM', $console;
	waitpid $console, 0;

	return ( $status, $text // '' );
}

SKIP: {
	my @absent = grep { !on_path($_) } qw(expect telnet);
	skip "no @absent on PATH", 3 * keys(%ARGS) * keys(%CAUSE) if @absent;

	for my $name ( sort keys %ARGS ) {
		for my $arch ( sort keys %CAUSE ) {
			my ( $status, $text ) =
				drive( "$dir/$name", $ARGS{$name}->($arch) );

			is( $status, 1,
				"$name stops with status 1 on a dead $arch device" );
			like( $text, $CAUSE{$arch},
				"and it names the cause of an $arch guest" );
			is( scalar( () = $text =~ /^==> /mg ),
				1, 'in one line' );
		}
	}
}

done_testing();
