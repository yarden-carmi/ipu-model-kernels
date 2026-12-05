{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set k = cr.tail ~ '.H' %}
{% macro lut(table, extra='') %}
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 {{ extra }} ;;
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}

{# Build the dyadic coefficients from nearby powers of two. #}
{% macro power(delta,slot) %}
{% for i in range(delta) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} {{ slot }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro coefficient(base,unit,count) %}
    LD.MULT R0 {{ base }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 {{ unit }} {{ cr.tmp }} ;;
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ unit }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR6 5 ; INC LR14 6 ; SET LR2 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR1 ; SET LR5 CR0 ;;
{{ power(1,'LR7') }}
{{ power(4,'LR6') }}
{{ power(4,'LR5') }}
{{ power(4,'LR14') }}
{{ coefficient('LR7','LR6',7) }}
{{ coefficient('LR5','LR14',5) }}
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR8 {{ k }} ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; INC LR13 128 ; DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ; SET LR10 LR13 ; SET LR11 LR13 ;;
    SUB LR5 LR7 CR1 ; INC LR10 128 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; INC LR11 128 ; BNE LR7 CR0 dispatch_single ;;
    BEQ {{ cr.tail }}.L {{ cr.full }}.L pair_start ;;
dispatch_single:
    BEQ LR8 CR0 single_start ;;
{% macro exp_store(ds, load='', first_load='', second_load='', third_load='') %}
{# Two dyadic terms approximate log2(e)/2 with relative error below 5e-5. #}
{% for index in ['LR0','LR13'] %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST {{ first_load }}{% else %} {{ third_load }}{% endif %} ;;
    MULT.RC.VE {{ index }} LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {{ load }}{% else %} {{ second_load }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% set act = 'relu' if act_out0 | default('identity') == 'identity' else act_out0 %}
{% macro store(ds, slot, extra='', fmt=root) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
{% macro sum_recip(ds, slot, first, extra='', offset='LR0', fmt=root, load_lut=true) %}
{% if load_lut %}{{ lut(cr.lut_reciprocal) }}{% endif %}
    MULT.RC.VS {{ slot }} 0 LR0 {{ ds }} {{ fmt }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ fmt }} {{ cr.tmp }} {{ offset }} {{ extra }} ;;
{% endmacro %}

generic_row:
{% set label = 'generic' %}
    SUB LR4 LR2 CR1 ; ADD LR9 LR2 LR7 ; SET LR15 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR1 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BEQ LR4 LR9 {{ label }}_max_tail ;;
{{ label }}_max_next:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR4 LR9 {{ label }}_max_next ;;
{{ label }}_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ;;
    ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; SUB LR4 LR2 CR1 ; SUB LR3 LR0 CR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; DEC LR15 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
{# The first chunk installs the rest of the exp2 table while forming its exponent. #}
{% set exp_next = '; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR5 ' ~ label ~ '_exp_loop' %}
{% macro exp_lut_segment(i) %}; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR15 ; INC LR15 1{% endmacro %}
{{ exp_store(full, exp_next, exp_lut_segment(2), exp_lut_segment(3), exp_lut_segment(4)) }}
    B {{ label }}_exp_tail ;;
{{ label }}_exp_loop:
{{ exp_store(full, exp_next) }}
{{ label }}_exp_tail:
{{ exp_store(tail, '; INC LR3 1') }}
{{ label }}_exp_ready:

{# Square the roots and take the reciprocal of their row sum. #}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ; SET LR3 CR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BEQ LR3 LR7 {{ label }}_sum_tail ;;
{{ label }}_sum_loop:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BLT.S LR3 LR7 {{ label }}_sum_loop ;;
{{ label }}_sum_tail:
{{ sum_recip(tail, 'LR0', false) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR4 LR2 CR1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; SET LR10 LR13 ; SET LR11 LR13 ; SET LR12 CR0 ;;
{# Ping-pong the roots. Scaling chunk LR3 loads the scaled chunk LR12,
   then storing that previous chunk prefetches the next root. #}
{% macro generic_scale(ds, slot, offset, extra='') %}
    MULT.RC.VE {{ slot }} LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.exps }} {{ offset }} {{ extra }} ;;
{% endmacro %}
{{ generic_scale(full, 'LR0', 'LR0', '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR11 ; INC LR3 1 ; DEC LR12 1 ; BEQ LR8 CR1 generic_normalize_tail') }}
{{ label }}_normalize_loop:
{{ generic_scale(full, 'LR11', 'LR3', '; LD.MULT R0 LR12 ' ~ cr.exps ~ ' ; INC LR12 1 ; INC.MODP2 LR10 LR13 8') }}
{{ store(full, 'LR10', '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR10 ; INC LR3 1 ; INC.MODP2 LR11 LR13 8 ; BLT.S LR3 LR7 generic_normalize_loop') }}
{{ label }}_normalize_tail:
{{ generic_scale(tail, 'LR11', 'LR3', '; LD.MULT R0 LR12 ' ~ cr.exps ~ ' ; INC LR12 1 ; INC.MODP2 LR10 LR13 8 ; ADD LR2 LR2 ' ~ k) }}
{{ store(full, 'LR10', '; LD.MULT R0 LR3 ' ~ cr.exps) }}
{{ store(tail, 'LR11', '; BLT.S LR2 ' ~ cr.M ~ ' generic_row') }}
    HALT ;;

{% set batch_rows = 32 %}
pair_start:
    SET LR9 CR0 ; SET LR5 CR0 ; DEC LR4 1 ;;
    INC LR9 {{ 2 * batch_rows }} ; INC LR5 {{ 2 * batch_rows - 3 }} ;;
    BLT.S {{ cr.M }} LR9 batch_fallback ;;
    SET LR9 {{ cr.M }} ;;
    DEC LR9 {{ 2 * batch_rows - 2 }} ;;
batch_start:
{{ lut(cr.lut_exp2, '; SET LR3 CR0 ; SET LR1 CR1') }}
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ;;
    DEC LR3 1 ;;
{% macro batch_exp(next_row) %}
{# The immediate coefficient lets each chunk form its exponent in two
   multiplies without a cyclic coefficient row. Keep both input chunks live
   through the max reduction, then reuse R1 for the broadcast maximum. #}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R1 LR12 {{ cr.in0 }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; ADD LR2 LR2 {{ k }} ;;
{% for i in range(2) %}
    MULT.VE LR0 {{ cr.half_log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% elif not next_row %}; SET LR15 CR0{% endif %} ;;
    MULT.EE LR13 {{ cr.half_log2e }} 0 {% if loop.last and not next_row %}LR15{% else %}LR0{% endif %} {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ; INC LR3 1 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% elif next_row %}; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1{% else %}; DEC LR0 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% for i in range(batch_rows) %}
{{ batch_exp(not loop.last) }}
{% endfor %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 {% if i == 0 %}; SET LR3 CR0{% elif i == 1 %}; DEC LR3 1{% endif %} ;;
{% endfor %}
    SET LR0 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ;;
{% macro batch_norm(next_row) %}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11 ; INC LR3 1 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.exps }} LR0 ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.exps }} LR1 ; LD.MULT R0 LR0 {{ cr.exps }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.exps }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {% if next_row %}; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ; BLT.S LR3 LR5 batch_norm_loop{% endif %} ;;
{% endmacro %}
batch_norm_loop:
{{ batch_norm(true) }}
{{ batch_norm(false) }}
    BLT.S LR2 LR9 batch_start ;;
    BEQ LR2 {{ cr.M }} batch_done ;;
    B batch_fallback ;;
batch_done:
    HALT ;;
batch_fallback:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; SET LR1 CR1 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
{% macro scale(ds, root_slot, exp_slot, extra='', fmt=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.exps }} {{ exp_slot }} {{ extra }} ;;
{% endmacro %}
{% macro pair_max() %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endmacro %}
pair_square_row:
{{ pair_max() }}
{% for i in range(3) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.LUT 3 {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.LUT 4 {{ cr.lut_exp2 }} LR15 ; INC LR15 1 ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
{{ sum_recip(full, 'LR11', false, '; SUB LR4 LR2 CR1 ; ADD LR2 LR2 ' ~ k) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(full, 'LR10', 'LR0', '; SET LR15 CR0') }}
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.exps ~ ' ; DEC LR15 1') }}
{{ store(full, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.exps ~ ' ; BEQ LR2 ' ~ cr.M ~ ' pair_square_last') }}
{{ store(full, 'LR11', '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; B pair_square_row') }}
pair_square_last:
{{ store(full, 'LR11') }}
    HALT ;;

{% if false %}
fast_init:
    LD.MULT R0 LR6 {{ cr.tmp }} ; SET LR15 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR15 10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
{% for i in range(2) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR15 ; B pair_cube_coeff{% endif %} ;;
{% endfor %}
pair_mixed_init:
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR8 CR0 ; INC LR7 125 ;;
tiny_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 tiny_loop ;;
{{ lut(cr.lut_exp2) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.scratch_qf }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR13 ;;
    SET LR9 {{ cr.M }} ; SET LR15 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR9 2 ;;
{% macro mixed_max(extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 {{ extra }} ;;
{% endmacro %}
    BEQ LR9 CR0 pair_mixed_prime ;;
    SET LR15 {{ cr.K }} ;;
pair_mixed_prime:
{{ mixed_max() }}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
pair_direct_row:
{{ lut(cr.lut_exp2) }}
{% set direct_q = cr.scratch_qf ~ '.H' %}
{% for i in range(2) %}
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; INC LR3 1{% endif %} ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ direct_q }} {{ cr.roots }} LR3 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% else %}; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ direct_q }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ direct_q }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ direct_q }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }} ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.in0 }} ; BEQ LR2 LR9 fast_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro fast_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ direct_q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ direct_q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ full }} {{ direct_q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ direct_q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
{{ fast_normalize('; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; SET LR3 CR0 ; INC LR15 2 ; BLT.S LR2 LR9 pair_direct_row') }}
    SET LR15 CR0 ; B pair_direct_row ;;
fast_last:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ fast_normalize() }}
    HALT ;;
unused_direct_row:
{# Cube the first chunk's roots, square the second's. Both reconstruct exp(x-max).
   Reduce the next row's maximum while loading this row's reciprocal. #}
{% set direct_q = root %}
{% for i in range(2) %}
    {% if loop.first %}MULT.RC.VV LR0 R0 0 LR0{% else %}MULT.VE LR0 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; INC LR3 1{% endif %} ;;
    {% if loop.first %}MULT.RC.VE LR0 LR13 0 LR0{% else %}MULT.EE LR13 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ direct_q }} {{ cr.roots }} LR3 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% else %}; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10{% endif %} ;;
{% endfor %}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.exps }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT R0 LR0 {{ cr.exps }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }} ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.in0 }} ; BEQ LR2 LR9 pair_direct_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro direct_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.roots }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.exps }} LR14 ;;
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.roots, fmt=direct_q) }}
{{ store(full, 'LR14', '; LD.MULT R0 LR1 ' ~ cr.exps, direct_q) }}
{{ store(full, 'LR11', extra, direct_q) }}
{% endmacro %}
{{ direct_normalize('; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; SET LR3 CR0 ; INC LR15 2 ; BLT.S LR2 LR9 pair_direct_row') }}
    SET LR15 CR0 ; B pair_direct_row ;;
pair_direct_last:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ direct_normalize() }}
    HALT ;;

pair_cube_coeff:
{{ lut(cr.lut_exp2) }}
{# log2(e)/3, approximated by dyadic terms before rounding to the input QF. #}
    SET LR5 CR0 ; SET LR3 CR0 ; SET LR7 CR1 ;;
    INC LR5 2 ; INC LR3 3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ power(1,'LR7') }}
{{ power(5,'LR6') }}
{{ power(2,'LR14') }}
{{ power(3,'LR5') }}
{{ power(3,'LR3') }}
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    SET LR14 LR13 ; SET LR3 CR0 ; B pair_mixed_init ;;

{% endif %}
single_start:
    SET LR9 {{ cr.M }} ; SET LR1 CR1 ; DEC LR4 1 ;;
    DEC LR9 1 ; BEQ LR9 CR1 single_last ;;
{% macro single_max(extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 {{ extra }} ;;
{% endmacro %}
{% macro single_exp(extra='', prefetch='') %}
{{ single_max() }}
{{ lut(cr.lut_exp2) }}
{{ exp_store(tail, extra, '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', prefetch) }}
{% endmacro %}
{# Batches of 64 rows: exp of every row first (one exp2 table load), then the sums and scales (one reciprocal table load). #}
b_entry:
    BEQ LR2 {{ cr.M }} single_done ;;
    SET LR14 LR2 ;;
    INC LR14 63 ;;
    BLT.S LR9 LR14 single_row ;;
    SET LR5 CR0 ; SET LR12 CR0 ;;
    INC LR12 62 ;;
{{ lut(cr.lut_exp2) }}
b_p1:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ root }} {{ cr.roots }} LR3 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; ADD LR3 LR5 CR1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ root }} {{ cr.roots }} LR3 ; INC LR5 2 ; BLT.S LR5 LR12 b_p1 ;;
{{ lut(cr.lut_reciprocal, '; SET LR5 CR0 ; SET LR6 CR1') }}
    LD.MULT.CYCLIC LR5 {{ cr.roots }} LR10 ; SET LR12 CR0 ;;
    INC LR12 64 ;;
b_p2:
    MULT.RC.VS LR10 0 LR0 {{ tail }} {{ root }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR6 {{ cr.roots }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ tail }} {{ root }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ root }} {{ cr.exps }} LR0 ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ root }} {{ cr.exps }} LR1 ; LD.MULT R0 LR0 {{ cr.exps }} ; INC LR5 2 ; INC LR6 2 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.exps }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR10 ; BLT.S LR5 LR12 b_p2 ;;
    B b_entry ;;
single_row:
{# Interleave two short rows so their root, reciprocal and scaled-root loads
   can issue alongside arithmetic for the other row. #}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
{{ single_exp('; LD.MULT R0 LR2 ' ~ cr.in0) }}
{{ single_max('; SET LR3 CR1') }}
{{ exp_store(tail, '', '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', '; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR10') }}
{{ sum_recip(tail, 'LR10', true, '; LD.MULT.CYCLIC LR1 ' ~ cr.roots ~ ' LR11') }}
{{ sum_recip(tail, 'LR11', true, '; LD.MULT R1 LR0 ' ~ cr.tmp, 'LR1', load_lut=false) }}
{{ scale(tail, 'LR10', 'LR0', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
{{ scale(tail, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.exps) }}
{{ store(tail, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.exps) }}
{{ store(tail, 'LR11', '; BLT.S LR2 LR9 single_row') }}
    BEQ LR2 {{ cr.M }} single_done ;;
single_last:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
{{ single_exp() }}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ;;
{{ sum_recip(tail, 'LR10', true) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(tail, 'LR10', 'LR0') }}
    LD.MULT R0 LR0 {{ cr.exps }} ;;
{{ store(tail, 'LR10') }}
single_done:
    HALT ;;
