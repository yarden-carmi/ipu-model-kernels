{% macro vec(idx='LR0') %}MULT.RC.VE {{ idx }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endmacro %}
{% macro store(base, ptr, ds=cr.full, qf=cr.qf_in0, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ qf }}.L {{ base }} {{ ptr }}{% endmacro %}
{% macro output(base=cr.out0) %}{{ store(base, 'LR15', cr.full if base == cr.out0 and in0_d1 == 128 and in0_d3 <= 128 else cr.pair_valid, cr.qf_in0 if base != cr.out0 else cr.qf_out0, 'identity' if base != cr.out0 else act_out0 | default('identity')) }}{% endmacro %}
{% if in0_d0 == 1 and in0_d1 == 64 and in0_d3 <= 128 and out0_d3 == 56 %}
{# A half-row rotation on even channels lets a cyclic window join two
   channels before decimation. The right half uses the next pair around
   the channel ring; undo its one-channel rotation at the final store. #}
{% set t = namespace(w=[]) %}
{% macro word(idx='', stride='', off=0, ld=-1, slot=0, bank=0, st=-1, sb=0) %}
{% set t.w = t.w + [(idx, stride, off, ld, slot, bank, st, sb)] %}
{% endmacro %}
{% set slots = ['LR0','LR3','LR4','LR5'] %}
{% set joins = ['LR6','LR7','LR8','LR9'] %}
{% set offs = ['LR0','LR10','LR11','LR12'] %}
{% macro pool4(rot, tail='', first=false) %}
    {{ vec('LR6' if rot else 'LR0') }} ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR4 ; {% if not first %}INC LR10 1 ; {% endif %}ADD LR1 LR1 LR14 ;;
    {{ vec('LR7') }} ; ACC.MAX ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 {% if first %}; SET LR12 CR0 ; ADD LR11 LR4 CR1{% endif %} ;;
    {{ vec('LR8' if rot else 'LR4') }} ; ACC.MAX ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ; ADD LR2 LR2 LR14 {% if first %}; INC LR12 63{% endif %} ;;
    {{ vec('LR9' if rot else 'LR11') }} ; ACC.MAX ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; {{ store(cr.stage,'LR10') }} ; {{ 'DEC LR7 64' if rot else 'INC LR7 64' }}{{ tail }} ;;
{% endmacro %}
{# The two right-hand streams have 16 and 8 pixels respectively.
   Keep raw parity in the latter until x4 padding can be cut with it. #}
{% for g in range(16) %}
    {{ word(joins[0], '16 on off', 0, 4*g+3, 3) }}
    {{ word(joins[2], '16 on off', 2, (4*g+4)%64, 0, 0, g, 1) }}
    {{ word(joins[1], '16 on on', 2 if g%2==0 else 0) }}
    {{ word(joins[3], '16 on on', 3 if g%2==0 else 1, -1, 0, 0, 16+g, 1) }}
    {{ word(joins[1], '16 off on_inv', 0, (4*g+5)%64, 1) }}
    {{ word(joins[3], '16 off on_inv', 2, (4*g+6)%64, 2, 0, 32+g, 1) }}
{% endfor %}
{# Regular bit exchange, with one initial prefetch per pass. #}
{% macro exchange(n, start, bank) %}
    {{ word(ld=start, bank=bank) }}
{% for parity in range(2) %}
{% for i in range(n) %}
    {{ word(slots[i%2], '16 ' ~ ('on_inv' if parity else 'on') ~ ' off', 2*(i%2), start+((i+1)%n) if i+1<n or parity==0 else -1, (i+1)%2, bank, start+parity*(n//2)+i//2 if i%2 else -1, 1-bank) }}
{% endfor %}
{% endfor %}
{% endmacro %}
{% for pass in range(4) %}{{ exchange(16, 0, 1-pass%2) }}{% endfor %}
{# Merge the alternating half-rows while exchanging x0. #}
{% for g in range(4) %}
{% if g==0 %}
    {{ word(ld=16+4*g, slot=0, bank=1) }}
    {{ word(ld=17+4*g, slot=1, bank=1) }}
{% endif %}
    {{ word(joins[0], '16 on off', 0, 18+4*g, 2, 1) }}
    {{ word(ld=19+4*g, slot=3, bank=1) }}
    {{ word(joins[2], '16 on off', 2, -1, 0, 0, 16+g, 0) }}
    {{ word(joins[0], '16 on_inv off', 0, 20+4*g if g<3 else -1, 0, 1) }}
    {{ word(joins[2], '16 on_inv off', 2, 21+4*g if g<3 else -1, 1, 1, 20+g, 0) }}
{% endfor %}
{% for pass in range(2) %}{{ exchange(8,16,pass%2) }}{% endfor %}
{# Discard raw parity and the padded x4 half together. #}
{{ word(ld=32,bank=1) }}
{% for i in range(16) %}
    {{ word(slots[i%2], '16 on on', i%4, 33+i if i<15 else -1, (i+1)%2, 1, 32+i//4 if i%4==3 else -1, 0) }}
{% endfor %}
{% for pass in range(2) %}{{ exchange(4,32,pass%2) }}{% endfor %}
{# Final outputs. The high streams use duplicate cyclic slots so a
   -2-element window rotates the deinterleaved channels right by one. #}
{{ word(ld=0,bank=1) }}
{% for p in range(2) %}
{% for i in range(16) %}
    {{ word(slots[i%2], '16 ' ~ ('on_inv' if p else 'on') ~ ' off', 0, (i+1)%16 if p==0 or i<15 else -1, (i+1)%2, 1, p*16+i, 2) }}
{% endfor %}
{% endfor %}
{% for n,start,base,step in [(4,32,40,4),(8,16,32,16)] %}
{{ word(ld=start,bank=0) }}
{{ word(ld=start,slot=1,bank=0) }}
{% for i in range(n) %}
    {{ word('LR8' if i%2 else 'LR9', '16 on off', 0, start+i+1 if i+1<n else -1, 0 if i%2 else 2, 0, base+i, 2) }}
    {{ word('LR8' if i%2 else 'LR9', '16 on_inv off', 0, start+i+1 if i+1<n else -1, 1 if i%2 else 3, 0, base+step+i, 2) }}
{% endfor %}
{% endfor %}
{# Merge idle load-only words into their predecessor whenever possible. #}
{% set a = namespace(w=[]) %}
{% for w in t.w %}
{% if not w[0] and a.w and a.w[-1][3] == -1 %}
{% set a.w = a.w[:-1] + [a.w[-1][:3] + w[3:6] + a.w[-1][6:]] %}
{% else %}{% set a.w = a.w + [w] %}{% endif %}
{% endfor %}
    SET LR0 CR0 ; SET LR3 {{ cr.slot128 }} ; SET LR13 CR0 ;;
    ADD LR4 LR3 LR3 ; SET LR6 CR0 ; SET LR15 CR0 ;;
    ADD LR5 LR4 LR3 ; INC LR6 64 ; DEC LR15 1 ;;
fast_line:
    ADD LR7 LR6 CR1 ; ADD LR8 LR4 LR6 ; SET LR1 LR13 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR3 ; ADD LR2 LR13 CR1 ; ADD LR9 LR8 CR1 ; SET LR10 CR0 ;;
    {{ pool4(true, first=true) }}
    {{ pool4(false) }}
fast_pool:
    {{ pool4(true) }}
    {{ pool4(false, ' ; BLT.S LR10 LR12 fast_pool') }}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR10 CR1 ; LD.MULT.CYCLIC LR0 {{ cr.stage }} LR0 ;;
    INC LR1 1 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.stage }} LR3 ;;
    INC LR1 2 ; INC LR11 2 ; INC LR12 3 ; LD.MULT.CYCLIC LR11 {{ cr.stage }} LR4 ;;
{% set bank = [cr.stage,cr.pooled,cr.out0] %}
{% set r = namespace(ld=3, st=0, out=-1) %}
{% for block in range((a.w|length+31)//32) %}
{% for j in range(32) %}
{% set i = block*32+j %}
{% if i < a.w|length %}
{% set w = a.w[i] %}
{% set setup = {0:'ADD LR7 LR3 LR6', 1:'ADD LR9 LR5 LR6', 96:'SET LR9 ' ~ cr.slot128, 97:'DEC LR9 2', (a.w|length)-30:'SET LR8 LR5', (a.w|length)-29:'DEC LR8 2', (a.w|length)-4:'SET LR12 ' ~ cr.output_rows, (a.w|length)-3:'DEC LR12 16'} %}
    {% if w[0] %}{{ vec(w[0]) }} ; ACC.STRIDE {{ w[1] }} {{ offs[w[2]] }} ; {% endif %}{% if w[3] != -1 %}LD.MULT.CYCLIC LR1 {{ bank[w[5]] }} {{ slots[w[4]] }} ; {% if r.ld != w[3] %}{{ 'INC' if w[3]>r.ld else 'DEC' }} LR1 {{ (w[3]-r.ld)|abs }} ; {% endif %}{% set r.ld=w[3] %}{% endif %}{% if w[6] != -1 %}{% if w[7] == 2 %}{{ 'INC' if w[6]>r.out else 'DEC' }} LR15 {{ (w[6]-r.out)|abs }} ; {{ output() }} ; {% set r.out=w[6] %}{% else %}{% if w[6]!=r.st %}{{ 'INC' if w[6]>r.st else 'DEC' }} LR2 {{ (w[6]-r.st)|abs }} ; {% endif %}{{ store(bank[w[7]],'LR2') }} ; {% set r.st=w[6] %}{% endif %}{% endif %}{% if i in setup %}{{ setup[i] }} ; {% endif %}{% if i==(a.w|length)-1 %}INC LR13 2 ; BLT.S LR15 LR12 fast_line{% else %}NOP{% endif %} ;;
{% endif %}
{% endfor %}
{% endfor %}
    HALT ;;
{% elif (in0_d1 == 64 and in0_d3 <= 128) or (in0_d1 == 128 and in0_d0 == 1 and in0_d2 <= 28 and in0_d3 <= 56) %}
{# Pool pairs of channels and pack their even lanes in one scratch row. #}
{% macro pool(ptr, extra='') %}
    {{ vec() }} ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
    {{ vec('LR4') }} ; ACC.MAX ;;
    {{ vec('LR3') }} ; ACC.MAX ; ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR14 ;;
    {{ vec('LR5') }} ; ACC.MAX ; {{ store(cr.stage, ptr, cr.full) }}{{ extra }} ;;
{% endmacro %}
{# Trade the lowest pixel lane bit for the lowest channel row bit.
   The last prefetch lands in scratch padding and is not consumed. #}
{% macro shuffle(tag, src, dst, nextsrc) %}
{% if in0_d1 == 128 %}
{% for parity in ['on', 'on_inv'] %}
    SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ src }} LR0 {% if loop.first %}; SET LR9 CR0{% endif %} ;;
{{ tag }}_{{ parity }}:
    {{ vec() }} ; ACC.STRIDE 16 {{ parity }} off LR0 ; LD.MULT.CYCLIC LR1 {{ src }} LR3 ; INC LR1 1 ;;
    {{ vec('LR3') }} ; ACC.STRIDE 16 {{ parity }} off LR11 ; LD.MULT.CYCLIC LR1 {{ src }} LR0 ; INC LR1 1 ; INC LR9 1 ; {{ store(dst, 'LR9') }} ; BLT.S LR1 LR7 {{ tag }}_{{ parity }} ;;
{% endfor %}
{% else %}
{% for parity in ['on', 'on_inv'] %}
{% set firstparity = loop.first %}
{% for n in range(16) %}
    {{ vec() }} ; ACC.STRIDE 16 {{ parity }} off LR0 ; LD.MULT.CYCLIC LR1 {{ src }} LR3 ; INC LR1 1 {% if firstparity and loop.first %}; SET LR9 CR0{% endif %} ;;
    {{ vec('LR3') }} ; ACC.STRIDE 16 {{ parity }} off LR11 ; LD.MULT.CYCLIC LR1 {{ (src if firstparity else nextsrc) if loop.last else src }} LR0 ; {{ 'SET LR1 CR1' if loop.last else 'INC LR1 1' }} ; INC LR9 1 ; {{ store(dst, 'LR9') }} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}
{% for half in range(2 if in0_d1 == 128 else 1) %}
    SET LR0 CR0 ; SET LR3 {{ cr.slot128 }} ; SET LR4 CR1 ;;
    ADD LR5 LR3 CR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 32 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    INC LR8 33 ; INC LR11 2 ; SET LR12 CR0 ;;
    INC LR12 30 ; SET LR15 {{ cr.width if in0_d1 == 128 and half else 'CR0' }} ; SET LR13 {{ cr.output_rows if half else 'CR0' }} ;;
{% if in0_d1 == 128 and half == 0 %}
    INC LR15 34 ;;
{% endif %}
    DEC LR15 1 ;;
batch_{{ half }}:
    SET LR10 CR0 ; SET LR6 LR13 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    SET LR1 LR6 ; ADD LR2 LR6 CR1 ; SET LR9 CR0 ;;
pack_{{ half }}:
    {{ pool('LR7', ' ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0') }}
    {{ pool('LR8', ' ; LD.MULT.CYCLIC LR7 ' ~ cr.stage ~ ' LR3') }}
    {{ vec('LR3') }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR8 {{ cr.stage }} LR0 ;;
    {{ vec() }} ; ACC.STRIDE 64 on off LR11 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR9 1 ; {{ store(cr.pooled, 'LR9') }} ; BLT.S LR9 LR12 pack_{{ half }} ;;
    {{ pool('LR7', ' ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0') }}
    {{ pool('LR8', ' ; LD.MULT.CYCLIC LR7 ' ~ cr.stage ~ ' LR3') }}
    {{ vec('LR3') }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR8 {{ cr.stage }} LR0 ;;
    {{ vec() }} ; ACC.STRIDE 64 on off LR11 ; LD.MULT.CYCLIC LR1 {{ cr.pooled }} LR0 ; SET LR1 CR1 ; INC LR9 1 ; {{ store(cr.pooled, 'LR9') }} ;;
    {{ shuffle('a' ~ half, cr.pooled, cr.stage, cr.stage) }}
    {{ shuffle('b' ~ half, cr.stage, cr.pooled, cr.pooled) }}
    {{ shuffle('c' ~ half, cr.pooled, cr.stage, cr.stage) }}
    {{ shuffle('d' ~ half, cr.stage, cr.pooled, cr.pooled) }}
    {{ shuffle('e' ~ half, cr.pooled, cr.stage, cr.stage) }}
{# Bit x5 is the only pixel bit still on the lanes; x0..x4 are
   the scratch row offset minus one. #}
{% set final_count = (out0_d3 - 1) % 32 + 1 %}
{% for block in range(2) %}
{% if block * 32 < out0_d3 %}
{% for x in range([32, out0_d3 - block * 32] | min) %}
{% set last_block = block == (out0_d3 - 1) // 32 %}
{% set remaining = final_count - x - 1 %}
{# Prepare the next scanline while emitting the last three output rows. #}
{% macro final(x, next) %}
{% set restart = '' %}
{% if last_block and final_count >= 3 %}
{% if remaining == 2 %}{% set restart = ' ; INC LR6 2' %}
{% elif remaining == 1 %}{% set restart = ' ; ADD LR2 LR6 CR1' %}
{% elif remaining == 0 %}{% set restart = ' ; LD.MULT.CYCLIC LR6 ' ~ cr.in0 ~ ' LR0 ; SET LR1 LR6 ; SET LR9 CR0' %}
{% endif %}
{% endif %}
    {{ vec('LR3' if x % 2 else 'LR0') }} ; ACC.STRIDE 16 {{ 'on_inv' if block % 2 else 'on' }} off LR0 ; {{ output(cr.stage if in0_d1 == 128 else cr.out0) }} ; INC LR15 1{{ next }}{{ restart }} ;;
{% endmacro %}
{% if x == 0 and in0_d1 == 128 %}
    SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.stage }} LR0 ;;
{% endif %}
    {{ final(x, (' ; LD.MULT.CYCLIC LR1 ' ~ cr.stage ~ (' LR0' if x % 2 else ' LR3') ~ ' ; INC LR1 1') if not loop.last else (' ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 ' ~ cr.stage ~ ' LR0' if block == 0 and out0_d3 > 32 else '')) }}
{% endfor %}
{% endif %}
{% endfor %}
{% if final_count < 3 %}
    INC LR6 2 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    SET LR1 LR6 ; ADD LR2 LR6 CR1 ; SET LR9 CR0 ;;
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{ cr.height_last }} pack_{{ half }} ;;
{% if in0_d1 == 64 %}
    ADD LR13 LR13 {{ cr.batch_rows }} ; BLT.S LR15 {{ cr.output_rows }} batch_{{ half }} ;;
{% endif %}
{% endfor %}
{% if in0_d1 == 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.slot128 }} ; SET LR4 {{ cr.width }} ; SET LR11 CR0 ;;
    SET LR15 CR0 ;;
    INC LR1 34 ; INC LR2 34 ;;
    INC LR11 2 ; DEC LR15 1 ; LD.MULT.CYCLIC LR1 {{ cr.stage }} LR0 ;;
merge:
    {{ vec() }} ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR4 {{ cr.stage }} LR3 ;;
    {{ vec('LR3') }} ; ACC.STRIDE 64 off on LR11 ; LD.MULT.CYCLIC LR2 {{ cr.stage }} LR0 ; INC LR4 1 ; INC LR2 1 ; INC LR15 1 ; {{ store(cr.out0, 'LR15', cr.full, cr.qf_out0, act_out0 | default('identity')) }} ; BLT.S LR15 {{ cr.batch_rows }} merge ;;
{% endif %}
    HALT ;;
{% else %}
{# Small/general channel counts: reduce each 2x2 window directly into
   the channel lane of its final output row. #}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
fallback_batch:
    SET LR6 LR13 ; SET LR10 CR0 ;;
fallback_y:
    SET LR11 CR0 ; SET LR12 CR0 ;;
fallback_x:
{% if in0_d1 == 128 and in0_d3 <= 128 %}
{# RC windows may begin within three lanes of a 16-lane boundary.
   At x modulo 8 equal to 0, 1, or 7, aggregate each input row's
   two adjacent pixels together; use scalar taps for the other x. #}
{% for x in range(8) %}
{% if x in [0, 1, 7] %}
    SET LR1 LR6 ; ADD LR2 LR6 CR1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    SET LR4 LR11 ; ADD LR5 LR11 {{ cr.slot128 }} ; SET LR8 {{ cr.slot128 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
fallback_pair_{{ x }}:
    {{ vec('LR4') }} ; AGG.MAX.FIRST LR9 {{ cr.pair_valid }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR8 ; ADD LR1 LR1 LR14 ; INC LR9 1 ;;
    {{ vec('LR5') }} ; AGG.MAX LR9 {{ cr.pair_valid }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR14 ; BLT.S LR9 LR7 fallback_pair_{{ x }} ;;
{% else %}
    SET LR1 LR6 ; ADD LR2 LR6 CR1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    SET LR4 LR11 ; ADD LR5 LR11 CR1 ; ADD LR8 LR11 {{ cr.slot128 }} ;;
    ADD LR3 LR8 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fallback_scalar_{{ x }}:
{% for idx in ['LR4', 'LR5', 'LR8', 'LR3'] %}
    MULT.EE {{ idx }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR9 {{ cr.full }}.L{% if loop.first %} ; LD.MULT R1 LR2 {{ cr.in0 }} ; ADD LR1 LR1 LR14 ; INC LR9 1{% elif loop.last %} ; ADD LR2 LR2 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR9 LR7 fallback_scalar_{{ x }}{% endif %} ;;
{% endfor %}
{% endif %}
    {{ output() }} ; INC LR15 1 ; INC LR11 2 ; INC LR12 1 ;;
    BGE.S LR12 {{ cr.width }} fallback_x_done ;;
{% endfor %}
    BEQ LR0 LR0 fallback_x ;;
fallback_x_done:
{% else %}
    SET LR1 LR6 ; ADD LR2 LR6 {{ cr.row_step }} ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    SET LR4 LR11 ; ADD LR5 LR11 CR1 ; ADD LR8 LR11 {{ cr.slot128 }} ;;
    ADD LR3 LR8 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fallback_channel:
{% for idx in ['LR4', 'LR5', 'LR8', 'LR3'] %}
    MULT.EE {{ idx }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR9 {{ cr.full }}.L{% if loop.first %} ; LD.MULT R1 LR2 {{ cr.in0 }} ; ADD LR1 LR1 LR14 ; INC LR9 1{% elif loop.last %} ; ADD LR2 LR2 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR9 LR7 fallback_channel{% endif %} ;;
{% endfor %}
    {{ output() }} ; INC LR15 1 ; INC LR11 2 ; INC LR12 1 ;;
{% if in0_d3 > 128 %}
    BLT.S LR11 {{ cr.slot128 }} fallback_no_wrap ;;
    SET LR11 CR0 ; INC LR6 1 ;;
fallback_no_wrap:
{% endif %}
    BLT.S LR12 {{ cr.width }} fallback_x ;;
{% endif %}
{% if in0_d3 > 128 %}
    DEC LR6 1 ;;
{% endif %}
    ADD LR6 LR6 {{ cr.row_step }} ;;
    ADD LR6 LR6 {{ cr.row_step }} ;;
    INC LR10 1 ; BLT.S LR10 {{ cr.height_last }} fallback_y ;;
    ADD LR13 LR13 {{ cr.batch_rows }} ; BLT.S LR15 {{ cr.output_rows }} fallback_batch ;;
    HALT ;;
{% endif %}
