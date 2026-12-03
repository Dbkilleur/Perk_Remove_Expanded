
#using scripts\common\callbacks;
#using scripts\common\system;
#using scripts\common\utility;
#using scripts\common\values;
#using scripts\mp\common\perks\zombie\zombie_perks;
#using scripts\mp\common\utility\game_utility;
#using scripts\mp\currency;
#using scripts\mp\interaction;

#namespace zm_perk_remove;

function autoexec zm_perk_remove_autoexec()
{
    level.pr_v7_stage = "AUTOEXEC";
    level.pr_log_sequence = 0;
    level.pr_ui_remove_sequence = 0;
    setdvar( @"pr_ui_remove_sequence", "0" );
    setdvar( @"pr_wf_near", "0" );
    setdvar( @"pr_wf_prices", "" );
    setdvar( @"pr_prompt", "" );
    setdvar( @"pr_log_stage", "AUTOEXEC" );
    setdvar( @"pr_log_event", "0 AUTOEXEC" );
    level thread zm_perk_remove_start();
    level thread pr_purchase_monitor();
    level thread pr_wf_ui_monitor();
    level thread pr_wf_bridge();
}

function private remove_cost()
{
    return 0;
}

function private refund_amount( perk )
{
    if ( isarray( self.pr_paid ) && isdefined( self.pr_paid[ perk ] ) )
    {
        return self.pr_paid[ perk ];
    }
    return 0;
}

function private pr_owned_snapshot()
{
    owned = [];
    if ( !isarray( level._custom_perks ) )
    {
        return owned;
    }
    foreach ( key, info in level._custom_perks )
    {
        if ( key != "specialty_choice" && isdefined( info ) )
        {
            perk = info.str_perk_root ?? key;
            if ( self zombie_perks::has_perk( perk ) )
            {
                owned[ perk ] = 1;
            }
        }
    }
    return owned;
}

function private pr_valid_perk_debit( debit )
{
    return isdefined( debit ) && debit > 0 && debit <= 15000 && debit % 500 == 0;
}

function private pr_begin_purchase( perk, price )
{
    if ( !isdefined( perk ) || self zombie_perks::has_perk( perk ) )
    {
        return;
    }
    self.pr_wf_pending_time = undefined;
    self.pr_buy_perk = perk;
    self.pr_buy_balance = self essence_balance();
    self.pr_buy_price = price;
    self.pr_buy_low = self.pr_buy_balance;
    self.pr_buy_time = gettime();
}

function private pr_observe_purchase()
{
    if ( !isdefined( self.pr_buy_time ) )
    {
        return;
    }
    if ( gettime() - self.pr_buy_time > 5000 )
    {
        self.pr_buy_time = undefined;
        return;
    }
    balance = self essence_balance();
    if ( isdefined( balance ) && isdefined( self.pr_buy_low ) && balance < self.pr_buy_low )
    {
        self.pr_buy_low = balance;
    }
    if ( !self zombie_perks::has_perk( self.pr_buy_perk ) )
    {
        return;
    }
    paid = 0;
    if ( isdefined( self.pr_buy_balance ) && isdefined( self.pr_buy_low ) )
    {
        debit = self.pr_buy_balance - self.pr_buy_low;
        if ( isdefined( self.pr_buy_price ) && self.pr_buy_price > 0 )
        {
            if ( debit >= self.pr_buy_price )
            {
                paid = self.pr_buy_price;
            }
        }
        if ( paid <= 0 && pr_valid_perk_debit( debit ) )
        {
            paid = debit;
        }
    }
    if ( paid <= 0 )
    {
        return;
    }
    if ( !isarray( self.pr_paid ) )
    {
        self.pr_paid = [];
    }
    self.pr_paid[ self.pr_buy_perk ] = paid;
    pr_log( "purchase recorded " + self.pr_buy_perk + " " + paid );
    self.pr_buy_time = undefined;
}

function private pr_near_wf()
{
    if ( !isarray( level.a_s_perk_machines ) )
    {
        return false;
    }
    foreach ( m in level.a_s_perk_machines )
    {
        if ( isdefined( m ) && istrue( m.is_wunderfizz ) && isdefined( m.mdl_perk_machine ) && distancesquared( self.origin, m.mdl_perk_machine.origin ) < 160 * 160 && !machine_powered_off( m ) )
        {
            return true;
        }
    }
    return false;
}

function private pr_allow_inferred_wf_indices()
{
    return false;
}

function private pr_wf_key( index )
{
    if ( isarray( level.pr_wf_learned ) && isdefined( level.pr_wf_learned[ index ] ) )
    {
        return level.pr_wf_learned[ index ];
    }
    if ( index != 2 && index != 3 && !pr_allow_inferred_wf_indices() )
    {
        return undefined;
    }
    keys = [ "specialty_juggernog", "specialty_speedcola", "specialty_quickrevive", "specialty_staminup", "specialty_elemental_pop", "specialty_deadshot", "specialty_death_perception", "specialty_phd_flopper", "specialty_m_mod", "specialty_vulture_aid", "specialty_d_mod", "specialty_w_mod", "specialty_z_mod", "specialty_y_mod" ];
    if ( index < 1 || index > keys.size )
    {
        return undefined;
    }
    key = keys[ index - 1 ];
    if ( isarray( level._custom_perks ) && isdefined( level._custom_perks[ key ] ) )
    {
        return level._custom_perks[ key ].str_perk_root ?? key;
    }
    return undefined;
}

function private pr_wf_click( index )
{
    if ( !isarray( self.pr_previous_owned ) || !self pr_near_wf() || istrue( self.inlaststand ) || istrue( self.insertingarmorplate ) || !self val::get( "allow_zm_perks" ) )
    {
        self.pr_wf_armed = undefined;
        setdvar( @"pr_wf_ack", "OUT OF RANGE / BUSY" );
        return;
    }
    perk = pr_wf_key( index );
    previous_owned = self.pr_previous_owned;
    previous_balance = self.pr_previous_balance;
    if ( isdefined( self.pr_recent_gain_time ) && gettime() - self.pr_recent_gain_time < 500 && isarray( self.pr_before_gain ) )
    {
        previous_owned = self.pr_before_gain;
        previous_balance = self.pr_before_gain_balance;
    }
    if ( isdefined( self.pr_recent_debit_time ) && gettime() - self.pr_recent_debit_time < 500 && isdefined( self.pr_recent_debit_before ) && isdefined( previous_balance ) && self.pr_recent_debit_before > previous_balance )
    {
        previous_balance = self.pr_recent_debit_before;
    }
    if ( !isdefined( perk ) || !isdefined( previous_owned[ perk ] ) || !self zombie_perks::has_perk( perk ) )
    {
        self.pr_wf_armed = undefined;
        self.pr_wf_pending_index = index;
        self.pr_wf_pending_time = gettime();
        self.pr_wf_pending_before = previous_owned;
        self.pr_wf_pending_balance = previous_balance;
        self.pr_wf_pending_low = previous_balance;
        setdvar( @"pr_wf_ack", "PURCHASE / UNVERIFIED INDEX " + index );
        return;
    }
    if ( ( isdefined( self.pr_wf_pending_time ) && gettime() - self.pr_wf_pending_time < 1200 ) || ( isdefined( self.pr_wf_last_purchase_time ) && gettime() - self.pr_wf_last_purchase_time < 1200 ) )
    {
        self.pr_wf_armed = undefined;
        return;
    }
    if ( self is_eternal( perk ) )
    {
        self.pr_wf_armed = undefined;
        return;
    }
    if ( isdefined( self.pr_wf_armed ) && self.pr_wf_armed == index && gettime() - self.pr_wf_armed_time >= 60 && gettime() - self.pr_wf_armed_time <= 550 )
    {
        self.pr_wf_armed = undefined;
        setdvar( @"pr_wf_ack", "REMOVE " + perk );
        self pr_remove_owned( perk );
        return;
    }
    if ( isdefined( self.pr_wf_armed ) && self.pr_wf_armed == index && gettime() - self.pr_wf_armed_time < 60 )
    {
        return;
    }
    self.pr_wf_armed = index;
    self.pr_wf_armed_time = gettime();
    setdvar( @"pr_wf_ack", "ARMED " + perk );
    pr_log( "Wunderfizz first click " + index + " " + perk );
}

function private pr_wf_observe( owned )
{
    if ( !isdefined( self.pr_wf_pending_time ) || isdefined( self.pr_buy_time ) )
    {
        return;
    }
    if ( gettime() - self.pr_wf_pending_time > 5000 || !self pr_near_wf() )
    {
        self.pr_wf_pending_time = undefined;
        return;
    }
    balance = self essence_balance();
    if ( isdefined( balance ) && isdefined( self.pr_wf_pending_low ) && balance < self.pr_wf_pending_low )
    {
        self.pr_wf_pending_low = balance;
    }
    gained = [];
    foreach ( perk, flag in owned )
    {
        if ( !isdefined( self.pr_wf_pending_before[ perk ] ) )
        {
            gained[ gained.size ] = perk;
        }
    }
    if ( gained.size != 1 )
    {
        return;
    }
    perk = gained[ 0 ];
    debit = 0;
    if ( isdefined( self.pr_wf_pending_balance ) && isdefined( self.pr_wf_pending_low ) )
    {
        debit = self.pr_wf_pending_balance - self.pr_wf_pending_low;
    }
    if ( pr_valid_perk_debit( debit ) )
    {
        self.pr_paid[ perk ] = debit;
        self.pr_wf_last_purchase_time = gettime();
        level.pr_wf_learned[ self.pr_wf_pending_index ] = perk;
        setdvar( @"pr_wf_ack", "LEARNED " + self.pr_wf_pending_index + " " + perk + " " + debit );
        pr_log( "Wunderfizz recorded " + self.pr_wf_pending_index + " " + perk + " " + debit );
        self.pr_wf_pending_time = undefined;
    }
}

function private pr_wf_display_key( index )
{
    key = pr_wf_key( index );
    if ( isdefined( key ) )
    {
        return key;
    }
    keys = [ "specialty_juggernog", "specialty_speedcola", "specialty_quickrevive", "specialty_staminup", "specialty_elemental_pop", "specialty_deadshot", "specialty_death_perception", "specialty_phd_flopper", "specialty_m_mod", "specialty_vulture_aid", "specialty_d_mod", "specialty_w_mod", "specialty_z_mod", "specialty_y_mod" ];
    if ( index < 1 || index > keys.size )
    {
        return undefined;
    }
    key = keys[ index - 1 ];
    if ( isarray( level._custom_perks ) && isdefined( level._custom_perks[ key ] ) )
    {
        return level._custom_perks[ key ].str_perk_root ?? key;
    }
    return undefined;
}

function private pr_publish_wf_ui()
{
    if ( !self ishost() )
    {
        return;
    }
    if ( isdefined( self.pr_ui_last_poll ) && gettime() - self.pr_ui_last_poll < 100 )
    {
        return;
    }
    self.pr_ui_last_poll = gettime();
    near = "0";
    prices = "";
    if ( self pr_near_wf() && !istrue( self.inlaststand ) )
    {
        near = "1";
        for ( index = 1; index <= 14; index++ )
        {
            perk = pr_wf_display_key( index );
            if ( isdefined( perk ) && self zombie_perks::has_perk( perk ) && !self is_eternal( perk ) )
            {
                prices = prices + index + ":" + self refund_amount( perk ) + ";";
            }
        }
    }
    if ( !isdefined( self.pr_ui_last_near ) || self.pr_ui_last_near != near )
    {
        self.pr_ui_last_near = near;
        setdvar( @"pr_wf_near", near );
    }
    if ( !isdefined( self.pr_ui_last_prices ) || self.pr_ui_last_prices != prices )
    {
        self.pr_ui_last_prices = prices;
        setdvar( @"pr_wf_prices", prices );
    }
}

function private pr_wf_ui_monitor()
{
    level endon( #"game_ended" );
    for ( ;; )
    {
        if ( isdefined( level.players ) && isarray( level._custom_perks ) )
        {
            foreach ( p in level.players )
            {
                if ( isarray( p.pr_paid ) )
                {
                    p pr_publish_wf_ui();
                }
            }
        }
        waitframe();
    }
}

function private pr_purchase_monitor()
{
    level endon( #"game_ended" );
    level.pr_wf_learned = [];
    for ( ;; )
    {
        if ( isdefined( level.players ) && isarray( level._custom_perks ) )
        {
            foreach ( p in level.players )
            {
                owned = p pr_owned_snapshot();
                if ( !isarray( p.pr_paid ) )
                {
                    p.pr_paid = [];
                    p.pr_previous_owned = owned;
                    p.pr_previous_balance = p essence_balance();
                }
                foreach ( perk, flag in p.pr_previous_owned )
                {
                    if ( !isdefined( owned[ perk ] ) )
                    {
                        p.pr_paid[ perk ] = undefined;
                    }
                }
                current_balance = p essence_balance();
                if ( isdefined( p.pr_previous_balance ) && isdefined( current_balance ) && pr_valid_perk_debit( p.pr_previous_balance - current_balance ) )
                {
                    p.pr_recent_debit_before = p.pr_previous_balance;
                    p.pr_recent_debit_time = gettime();
                }
                foreach ( perk, flag in owned )
                {
                    if ( !isdefined( p.pr_previous_owned[ perk ] ) )
                    {
                        p.pr_before_gain = p.pr_previous_owned;
                        p.pr_before_gain_balance = p.pr_previous_balance;
                        p.pr_recent_gain_time = gettime();
                    }
                }
                p pr_observe_purchase();
                p pr_wf_observe( owned );
                if ( isdefined( p.pr_wf_armed ) && ( gettime() - p.pr_wf_armed_time > 550 || !p pr_near_wf() ) )
                {
                    p.pr_wf_armed = undefined;
                }
                p.pr_previous_owned = owned;
                p.pr_previous_balance = p essence_balance();
            }
        }
        waitframe();
    }
}

function private pr_wf_native_listener()
{
    self endon( #"disconnect" );
    level endon( #"game_ended" );
    for ( ;; )
    {
        self waittill( #"perk_choice_purchase", index );
        if ( !isdefined( index ) )
        {
            setdvar( @"pr_wf_ack", "NATIVE EVENT WITHOUT INDEX" );
            continue;
        }
        valid = undefined;
        for ( i = 1; i <= 14; i++ )
        {
            if ( index == i || index == "" + i )
            {
                valid = i;
                break;
            }
        }
        if ( !isdefined( valid ) )
        {
            setdvar( @"pr_wf_ack", "NATIVE INDEX INVALID" );
            continue;
        }
        if ( !self ishost() || !isarray( self.pr_previous_owned ) )
        {
            continue;
        }
        if ( !isdefined( level.pr_wf_transport ) )
        {
            level.pr_wf_transport = "NATIVE";
        }
        if ( level.pr_wf_transport != "NATIVE" )
        {
            continue;
        }
        setdvar( @"pr_wf_ack", "NATIVE RX " + valid );
        self pr_wf_click( valid );
    }
}

function private pr_wf_bridge()
{
    level endon( #"game_ended" );
    setdvar( @"pr_wf_click", "0" );
    setdvar( @"pr_wf_ack", "WAIT NATIVE / DVAR" );
    level.pr_wf_transport = undefined;
    last_click = "0";
    for ( ;; )
    {
        if ( isdefined( level.players ) )
        {
            foreach ( p in level.players )
            {
                if ( !istrue( p.pr_wf_native_started ) )
                {
                    p.pr_wf_native_started = 1;
                    p thread pr_wf_native_listener();
                }
            }
        }
        raw_packet = getdvar( @"pr_wf_click" );
        if ( isdefined( raw_packet ) && raw_packet != "" && raw_packet != "0" && raw_packet != last_click )
        {
            last_click = raw_packet;
            request = int( raw_packet );
            if ( request > 100 && request % 100 >= 1 && request % 100 <= 14 && isdefined( level.players ) )
            {
                waitframe();
                foreach ( p in level.players )
                {
                    if ( p ishost() && isarray( p.pr_previous_owned ) )
                    {
                        if ( !isdefined( level.pr_wf_transport ) )
                        {
                            level.pr_wf_transport = "DVAR";
                        }
                        if ( level.pr_wf_transport == "DVAR" )
                        {
                            setdvar( @"pr_wf_ack", "DVAR RX " + request % 100 );
                            p pr_wf_click( request % 100 );
                        }
                    }
                }
            }
        }
        transport = level.pr_wf_transport ?? "WAIT";
        if ( !isdefined( level.pr_wf_last_transport ) || transport != level.pr_wf_last_transport )
        {
            level.pr_wf_last_transport = transport;
            setdvar( @"pr_wf_transport", transport );
        }
        waitframe();
    }
}

function private essence_balance()
{
    if ( utility::issharedfuncdefined( #"points", #"get_points" ) )
    {
        amount = self utility::callsharedfunc( #"points", #"get_points" );
        if ( isdefined( amount ) )
        {
            return amount;
        }
    }
    if ( isarray( self.currency ) && isdefined( self.currency[ #"essence" ] ) )
    {
        return self.currency[ #"essence" ];
    }
    if ( isdefined( self.score ) )
    {
        return self.score;
    }
    return undefined;
}

function private supported_mode()
{
    mode = game_utility::getgametype();
    return mode == "zm_rb" || mode == "zm_rb_r_mod" || mode == "zm_rb_rh_mod";
}

function private pr_log( msg )
{
    logstring( "[Perk Remove - Expanded] " + msg );
    if ( !isdefined( level.pr_log_sequence ) )
    {
        level.pr_log_sequence = 0;
    level.pr_ui_remove_sequence = 0;
    setdvar( @"pr_ui_remove_sequence", "0" );
    setdvar( @"pr_wf_near", "0" );
    setdvar( @"pr_wf_prices", "" );
    setdvar( @"pr_prompt", "" );
    }
    level.pr_log_sequence++;
    setdvar( @"pr_log_event", level.pr_log_sequence + " " + msg );
}

function private zm_perk_remove_start()
{
    level endon( #"game_ended" );
    level.pr_v7_stage = "WAIT_MACHINE_LIST";
    setdvar( @"pr_log_stage", level.pr_v7_stage );
    while ( !isdefined( level.a_s_perk_machines ) )
    {
        wait 0.5;
    }
    level.pr_v7_stage = "LIST_FOUND";
    setdvar( @"pr_log_stage", level.pr_v7_stage );
    level thread bind_machines();
}

function private is_eternal( perk )
{
    return isdefined( self.perma_perks ) && arraycontains( self.perma_perks, perk );
}

function private bind_machines()
{
    level endon( #"game_ended" );
    for ( ;; )
    {
        level.pr_v7_stage = "SCAN_LIST";
        setdvar( @"pr_log_stage", level.pr_v7_stage );
        total = 0;
        ready = 0;
        pending = 0;
        skipped = 0;
        failed = 0;
        foreach ( s_machine in level.a_s_perk_machines )
        {
            total++;
            if ( !isdefined( s_machine ) || !isdefined( s_machine.mdl_perk_machine ) )
            {
                pending++;
                continue;
            }
            if ( istrue( s_machine.is_wunderfizz ) )
            {
                skipped++;
                continue;
            }
            interact = s_machine.mdl_perk_machine.interact;
            if ( !isdefined( interact ) )
            {
                pending++;
                continue;
            }
            if ( istrue( interact.pr_bound ) )
            {
                ready++;
                continue;
            }
            if ( istrue( interact.pw_bound ) || ( isdefined( level.zm_classic_perk_prices ) && !istrue( interact.zm_classic_perks_bound ) ) )
            {
                skipped++;
                continue;
            }
            level.pr_v7_stage = "WRAP_MACHINE " + total;
            setdvar( @"pr_log_stage", level.pr_v7_stage );
            wrap_machine( interact, false, s_machine );
            if ( istrue( interact.pr_bound ) )
            {
                ready++;
            }
            else
            {
                failed++;
            }
        }
        level.pr_v7_stage = "READY " + ready + "/" + total + " pending " + pending + " skipped " + skipped + " failed " + failed;
        setdvar( @"pr_log_stage", level.pr_v7_stage );
        wait 2;
    }
}

function private wrap_machine( interact, is_wunderfizz, s_machine )
{
    level.pr_v7_stage = "FIND_USE_CALLBACK";
    setdvar( @"pr_log_stage", level.pr_v7_stage );
    orig_use = undefined;
    if ( isarray( interact.interact_use_callbacks ) && interact.interact_use_callbacks.size > 0 )
    {
        orig_use = interact.interact_use_callbacks[ 0 ];
    }
    else if ( isarray( interact.var_d8e3b07237845727 ) && interact.var_d8e3b07237845727.size > 0 )
    {
        orig_use = interact.var_d8e3b07237845727[ 0 ];
    }
    if ( !isfunction( orig_use ) && isdefined( level.perk_machine_func ) )
    {

        if ( is_wunderfizz )
        {
            orig_use = level.perk_machine_func[ "on_use_choice" ];
        }
        else
        {
            orig_use = level.perk_machine_func[ "on_use" ];
        }
    }
    if ( !isfunction( orig_use ) || !isfunction( interact.interact_hint_callback ) )
    {
        if ( !istrue( interact.pr_failed ) )
        {
            interact.pr_failed = 1;
            pr_log( "could not wrap machine " + ( interact.script_notify ?? "?" ) + " use " + isfunction( orig_use ) + " hint " + isfunction( interact.interact_hint_callback ) );
        }
        return;
    }
    interact.pr_orig_use = orig_use;
    interact.pr_orig_hint = interact.interact_hint_callback;
    interact.pr_is_wunderfizz = is_wunderfizz;
    interact.pr_s_machine = s_machine;
    level.pr_v7_stage = "SET_USE_CALLBACK";
    setdvar( @"pr_log_stage", level.pr_v7_stage );
    interact interaction::set_interact_use_callback( &remove_use );
    level.pr_v7_stage = "SET_HINT_CALLBACK";
    setdvar( @"pr_log_stage", level.pr_v7_stage );
    interact interaction::set_interact_hint_callback( &remove_hint );
    interact.pr_bound = 1;
}

function private resolve_machine( usable, player )
{
    if ( isdefined( usable ) )
    {
        if ( isdefined( usable.pr_s_machine ) )
        {
            return usable.pr_s_machine;
        }
        if ( isdefined( usable.s_perk_machine ) )
        {
            return usable.s_perk_machine;
        }
    }
    if ( !isplayer( player ) || !isarray( level.a_s_perk_machines ) )
    {
        return undefined;
    }
    best = undefined;
    best_dist = 120 * 120;
    foreach ( s_machine in level.a_s_perk_machines )
    {
        if ( !isdefined( s_machine ) || !isdefined( s_machine.mdl_perk_machine ) )
        {
            continue;
        }
        dist = distancesquared( player.origin, s_machine.mdl_perk_machine.origin );
        if ( dist < best_dist )
        {
            best = s_machine;
            best_dist = dist;
        }
    }
    return best;
}

function private machine_interact( s_machine )
{
    if ( !isdefined( s_machine ) || !isdefined( s_machine.mdl_perk_machine ) )
    {
        return undefined;
    }
    return s_machine.mdl_perk_machine.interact;
}

function private machine_perk_key( s_machine )
{
    if ( !isdefined( s_machine ) || !isarray( level._custom_perks ) )
    {
        return undefined;
    }
    if ( isdefined( s_machine.pr_perk_key ) && isdefined( level._custom_perks[ s_machine.pr_perk_key ] ) )
    {
        return s_machine.pr_perk_key;
    }
    interact = machine_interact( s_machine );
    candidates = [ s_machine.script_noteworthy ];
    if ( isdefined( interact ) )
    {
        candidates[ candidates.size ] = interact.script_notify;
        candidates[ candidates.size ] = interact.zm_cp_perk;
    }
    foreach ( key in candidates )
    {
        if ( isdefined( key ) && key != "specialty_choice" && isdefined( level._custom_perks[ key ] ) )
        {
            s_machine.pr_perk_key = key;
            return key;
        }
    }

    if ( isdefined( s_machine.str_scriptable ) )
    {
        foreach ( key, info in level._custom_perks )
        {
            if ( key != "specialty_choice" && isdefined( info.str_scriptable ) && info.str_scriptable == s_machine.str_scriptable )
            {
                s_machine.pr_perk_key = key;
                return key;
            }
        }
    }
    return undefined;
}

function private learn_machine_perk( s_machine, hint )
{
    if ( !isdefined( s_machine ) || isdefined( s_machine.pr_perk_key ) || !isstruct( hint ) || !isarray( level._custom_perks ) )
    {
        return;
    }
    foreach ( key, info in level._custom_perks )
    {
        if ( key == "specialty_choice" || !isdefined( info ) )
        {
            continue;
        }
        if ( isdefined( hint.title ) && isdefined( info.hint_name ) && hint.title == info.hint_name
            || isdefined( hint.icon ) && isdefined( info.icon ) && hint.icon == info.icon
            || isdefined( hint.description ) && isdefined( info.buy_description ) && hint.description == info.buy_description )
        {
            s_machine.pr_perk_key = key;
            pr_log( "machine identified as " + key );
            return;
        }
    }
}

function private machine_perk( s_machine )
{
    key = machine_perk_key( s_machine );
    if ( !isdefined( key ) )
    {
        return undefined;
    }
    return level._custom_perks[ key ].str_perk_root ?? key;
}

function private machine_powered_off( s_machine )
{
    if ( !isdefined( s_machine ) )
    {
        return true;
    }
    mdl = s_machine.mdl_perk_machine;
    return isdefined( mdl ) && mdl isscriptableinstance() && mdl getscriptablepartstate( "base" ) == "power_off";
}

function private machine_currency( s_machine )
{
    if ( isdefined( s_machine ) && isdefined( s_machine.script_currency ) )
    {
        return s_machine.script_currency;
    }
    return #"essence";
}

function private perk_to_remove( s_machine )
{
    player = self;
    player.pr_reason = "ok";
    if ( !isdefined( s_machine ) )
    {
        player.pr_reason = "no machine found";
        return undefined;
    }
    if ( player.interactions_disabled || istrue( player.inlaststand ) )
    {
        player.pr_reason = "player busy/downed";
        return undefined;
    }
    if ( machine_powered_off( s_machine ) )
    {
        player.pr_reason = "no power";
        return undefined;
    }
    if ( istrue( s_machine.is_wunderfizz ) )
    {
        player.pr_reason = "wunderfizz";
        return undefined;
    }
    perk = machine_perk( s_machine );
    if ( !isdefined( perk ) )
    {
        player.pr_reason = "machine perk unknown (model " + ( s_machine.str_scriptable ?? "undefined" ) + ")";
        return undefined;
    }
    if ( !player zombie_perks::has_perk( perk ) )
    {
        player.pr_reason = "not owned " + perk;
        return undefined;
    }
    if ( player is_eternal( perk ) )
    {
        player.pr_reason = "eternal " + perk;
        return undefined;
    }
    return perk;
}

function private facing_machine( s_machine )
{
    if ( !isdefined( s_machine ) || !isdefined( s_machine.mdl_perk_machine ) )
    {
        return false;
    }
    origin = s_machine.mdl_perk_machine.origin;
    if ( distance2dsquared( self.origin, origin ) < 60 * 60 )
    {
        return true;
    }
    to_machine = origin - self.origin;
    to_machine = ( to_machine[ 0 ], to_machine[ 1 ], 0 );
    view = anglestoforward( self getplayerangles() );
    view = ( view[ 0 ], view[ 1 ], 0 );
    if ( lengthsquared( to_machine ) < 1 || lengthsquared( view ) < 0.0001 )
    {
        return true;
    }
    return vectordot( vectornormalize( view ), vectornormalize( to_machine ) ) > 0.64;
}

function private pr_prompt_facing( s_machine )
{
    if ( !isdefined( s_machine ) || !isdefined( s_machine.mdl_perk_machine ) )
    {
        return false;
    }
    delta = s_machine.mdl_perk_machine.origin - self.origin;
    flat = ( delta[ 0 ], delta[ 1 ], 0 );
    view = anglestoforward( self getplayerangles() );
    view = ( view[ 0 ], view[ 1 ], 0 );
    if ( lengthsquared( flat ) < 1 || lengthsquared( view ) < 0.0001 )
    {
        return false;
    }
    return vectordot( vectornormalize( view ), vectornormalize( flat ) ) > 0.72;
}

function private key_for( player )
{
    if ( isplayer( player ) && player usinggamepad() )
    {
        return "X";
    }
    return "F";
}

function private machine_label( s_machine )
{
    if ( !isdefined( s_machine ) )
    {
        return "none";
    }
    return s_machine.pr_perk_key ?? "?";
}

function private set_prompt_text( pr_msg )
{
    self.pr_prompt_seen = gettime();
    if ( !isdefined( level.pr_prompt_text ) || level.pr_prompt_text != pr_msg )
    {
        level.pr_prompt_text = pr_msg;
        setdvar( @"pr_prompt", pr_msg );
    }
    if ( !istrue( level.pr_prompt_watch ) )
    {
        level thread prompt_text_watch( self );
    }
}

function private prompt_text_watch( player )
{
    level.pr_prompt_watch = 1;
    while ( isdefined( player ) && isdefined( player.pr_prompt_seen ) && gettime() - player.pr_prompt_seen < 65 )
    {
        waitframe();
    }
    level.pr_prompt_text = "";
    setdvar( @"pr_prompt", "" );
    level.pr_prompt_watch = 0;
}

function private perk_display_name( perk )
{

    if ( !isdefined( level.pr_names ) )
    {
        level.pr_names = [];
        level.pr_names[ "specialty_juggernog" ] = "Jugger-Nog";
        level.pr_names[ "specialty_quickrevive" ] = "Quick Revive";
        level.pr_names[ "specialty_speedcola" ] = "Speed Cola";
        level.pr_names[ "specialty_staminup" ] = "Stamin-Up";
        level.pr_names[ "specialty_deadshot" ] = "Deadshot Daiquiri";
        level.pr_names[ "specialty_death_perception" ] = "Death Perception";
        level.pr_names[ "specialty_phd_flopper" ] = "PHD Flopper";
        level.pr_names[ "specialty_vulture_aid" ] = "Vulture Aid";
        level.pr_names[ "specialty_elemental_pop" ] = "Elemental Pop";
        level.pr_names[ "specialty_d_mod" ] = "Double Tap";
        level.pr_names[ "specialty_m_mod" ] = "Melee Macchiato";
        level.pr_names[ "specialty_w_mod" ] = "Wisp Tea";
        level.pr_names[ "specialty_y_mod" ] = "Widow's Wine";
        level.pr_names[ "specialty_z_mod" ] = "Mule Kick";
        level.pr_names[ "specialty_tombstone" ] = "Tombstone Soda";
    }
    name = undefined;
    if ( isstring( perk ) )
    {
        name = level.pr_names[ perk ];
    }
    if ( !isdefined( name ) )
    {
        name = "the perk";
    }
    return name;
}

function private remove_hint( usable, player )
{
    s_machine = resolve_machine( usable, player );
    if ( isdefined( s_machine ) && !istrue( s_machine.is_wunderfizz ) && !isdefined( machine_perk_key( s_machine ) ) )
    {

        orig0 = usable.pr_orig_hint;
        m_interact = machine_interact( s_machine );
        if ( !isfunction( orig0 ) && isdefined( m_interact ) )
        {
            orig0 = m_interact.pr_orig_hint;
        }
        if ( isfunction( orig0 ) )
        {
            learn_machine_perk( s_machine, self [[ orig0 ]]( usable, player ) );
        }
    }
    perk = undefined;
    if ( isplayer( player ) )
    {
        perk = player perk_to_remove( s_machine );
    }
    if ( !isdefined( perk ) )
    {
        orig = usable.pr_orig_hint;
        if ( !isfunction( orig ) )
        {
            interact = machine_interact( s_machine );
            if ( isdefined( interact ) )
            {
                orig = interact.pr_orig_hint;
            }
        }
        if ( isfunction( orig ) )
        {
            native_hint = self [[ orig ]]( usable, player );
            if ( isplayer( player ) && isdefined( s_machine ) && isstruct( native_hint ) )
            {
                player.pr_price_machine = s_machine;
                player.pr_price_seen = gettime();
                player.pr_price_value = native_hint.icon_text_value;
            }
            return native_hint;
        }
        return { #string:&"", #type:"HINT_NOBUTTON" };
    }

    perk_name = perk_display_name( s_machine.pr_perk_key );
    if ( perk_name == "the perk" )
    {
        perk_name = perk_display_name( perk );
    }
    if ( !player pr_prompt_facing( s_machine ) || distancesquared( player.origin, s_machine.mdl_perk_machine.origin ) >= 100 * 100 )
    {
        orig = usable.pr_orig_hint;
        if ( !isfunction( orig ) )
        {
            interact = machine_interact( s_machine );
            if ( isdefined( interact ) )
            {
                orig = interact.pr_orig_hint;
            }
        }
        if ( isfunction( orig ) )
        {
            return self [[ orig ]]( usable, player );
        }
        return { #string:&"", #type:"HINT_NOBUTTON" };
    }
    if ( player ishost() )
    {
        player set_prompt_text( "PR_REMOVE:" + player refund_amount( perk ) );
    }

    hint = { #buttoncallout:&"lua_menu/remove", #description:&"lua_menu/remove", #type:"HINT_BUTTON" };
    info = level._custom_perks[ perk ];
    if ( isdefined( info ) )
    {
        hint.title = info.hint_name;
        hint.icon = info.icon;
    }

    cost = remove_cost();
    if ( cost > 0 )
    {
        hint.icon_text_value = cost;
        hint.var_776a268784e089af = &"shared_hintstrings/cost_essence";
        if ( !player currency::can_afford( machine_currency( s_machine ), cost ) )
        {
            hint.aux_text = &"shared_hintstrings/not_enough_essence";
            hint.var_776a268784e089af = &"shared_hintstrings/cost_essence_not_enough";
            hint.interactable = 0;
        }
    }
    return hint;
}

function private remove_use( player )
{
    if ( isplayer( player ) )
    {
        pr_log( "^2[Perk Remove - Expanded] ^7USE CALLBACK" );
    }
    if ( !isplayer( player ) )
    {
        pr_log( "USE CALLBACK: invalid player" );
        return;
    }

    if ( isdefined( player.pr_last_remove_time ) && gettime() - player.pr_last_remove_time < 1500 )
    {
        pr_log( "USE CALLBACK: cooldown" );
        return;
    }

    s_machine = resolve_machine( self, player );
    perk = player perk_to_remove( s_machine );
    pr_log( "[Perk Remove - Expanded] " + player.pr_reason );

    if ( !isdefined( perk ) )
    {
        orig = self.pr_orig_use;
        if ( !isfunction( orig ) )
        {
            interact = machine_interact( s_machine );
            if ( isdefined( interact ) )
            {
                orig = interact.pr_orig_use;
            }
        }
        if ( isfunction( orig ) )
        {
            purchase_perk = machine_perk( s_machine );
            if ( isdefined( purchase_perk ) && !player zombie_perks::has_perk( purchase_perk ) )
            {
                price = undefined;
                if ( isdefined( player.pr_price_machine ) && player.pr_price_machine === s_machine && isdefined( player.pr_price_seen ) && gettime() - player.pr_price_seen < 1000 )
                {
                    price = player.pr_price_value;
                }
                player pr_begin_purchase( purchase_perk, price );
            }
            self [[ orig ]]( player );
        }
        return;
    }
    if ( !player facing_machine( s_machine ) || distancesquared( player.origin, s_machine.mdl_perk_machine.origin ) >= 100 * 100 )
    {
        return;
    }
    if ( istrue( player.insertingarmorplate ) || !player val::get( "allow_zm_perks" ) )
    {
        pr_log( "USE CALLBACK: armor/perk restrictions" );
        return;
    }

    cost = remove_cost();
    if ( cost > 0 && !player currency::attempt_purchase( machine_currency( s_machine ), cost, 1, undefined, #"perk" ) )
    {
        return;
    }

    player pr_remove_owned( perk );
}

function private pr_remove_owned( perk )
{
    player = self;
    if ( !isdefined( perk ) || !player zombie_perks::has_perk( perk ) || player is_eternal( perk ) )
    {
        return;
    }
    if ( isdefined( player.pr_last_remove_time ) && gettime() - player.pr_last_remove_time < 1500 )
    {
        return;
    }
    amount = player refund_amount( perk );
    if ( amount <= 0 )
    {
        pr_log( "No recorded payment for " + perk );
    }
    pr_log( "[Perk Remove - Expanded] TAKE_PERK" );
    if ( !player zombie_perks::take_perk( perk, 0 ) )
    {

        pr_log( "[Perk Remove - Expanded] TAKE_PERK REFUSED" );
        return;
    }
    player.pr_last_remove_time = gettime();

    if ( isarray( player.var_9413068bac411438 ) )
    {
        player.var_9413068bac411438 = arrayremove( player.var_9413068bac411438, [ perk ] );
    }

    if ( isdefined( player.a_laststand_lost_perks ) )
    {
        player.a_laststand_lost_perks = arrayremove( player.a_laststand_lost_perks, [ perk ] );
    }
    if ( isdefined( player.var_f1650ed763b03141 ) )
    {
        player.var_f1650ed763b03141 = arrayremove( player.var_f1650ed763b03141, [ perk ] );
    }
    if ( player ishost() )
    {
        level.pr_ui_remove_sequence = level.pr_ui_remove_sequence + 1;
        setdvar( @"pr_ui_remove_sequence", "" + level.pr_ui_remove_sequence );
    }
    player playsoundtoplayer( #"ui_zm_core_purchase_success", player );
    pr_log( "[Perk Remove - Expanded] REMOVED" );
    if ( isarray( player.pr_paid ) )
    {
        player.pr_paid[ perk ] = undefined;
    }
    if ( amount > 0 )
    {
        if ( !utility::issharedfuncdefined( #"points", #"set_points" ) )
        {

            pr_log( "REFUND FAILED: set_points missing" );
            return;
        }
        balance = player essence_balance();
        if ( !isdefined( balance ) )
        {

            pr_log( "REFUND FAILED: balance unavailable" );
            return;
        }
        pr_log( "refund request: " + balance + " + " + amount );
        player utility::callsharedfunc( #"points", #"set_points", balance + amount );
        waitframe();
        after = player essence_balance();
        if ( isdefined( after ) )
        {
            pr_log( "refund balance after: " + after );
        }
        else
        {

            pr_log( "refund requested; balance not readable" );
        }
    }
}
