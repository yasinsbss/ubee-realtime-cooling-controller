proc hw4_analyze {folder} {
    set f [open [file join $folder events.csv] r]
    gets $f
    set out [open [file join $folder timing.csv] w]
    puts $out "task,jobs,period,deadline,min_response,max_response,response_jitter,min_slack"
    set periods {400 600 1200 2400}
    set limits {180 340 500 800}
    while {[gets $f line]>=0} {
        lassign [split [string trim $line] ,] scenario tick due done expired
        if {$scenario != 1} continue
        for {set i 0} {$i<4} {incr i} {
            if {$due & (1<<$i)} {set origin($i) $tick}
            if {$done & (1<<$i)} {lappend samples($i) [expr {$tick-$origin($i)}]}
        }
    }
    close $f
    set i 0
    foreach task {Safety Sensor Fan UART} p $periods d $limits {
        set values [lsort -integer $samples($i)]
        set lo [lindex $values 0]
        set hi [lindex $values end]
        set n [llength $values]
        puts $out "$task,$n,$p,$d,$lo,$hi,[expr {$hi-$lo}],[expr {$d-$hi}]"
        if {$n!=14400/$p || $hi>$d} {close $out; error "Unexpected timing for $task"}
        incr i
    }
    close $out
    set f [open [file join $folder status.txt] r]
    set data [read $f]
    close $f
    if {[string first "PASS HW4" $data]<0} {error "HW4 failed. Inspect status.txt and simulation output"}
    foreach line [split $data "\n"] {
        if {[regexp {IRQ case=[27] latency_ns=([0-9]+)} $line -> ns]} {lappend delays $ns}
    }
    set delays [lsort -integer $delays]
    if {[llength $delays]!=50 || [lindex $delays end]>3000} {error "IRQ test failed"}
    puts "IRQ 50/50, min [lindex $delays 0] ns, max [lindex $delays end] ns"
    puts "PASS HW4 - $folder"
}
