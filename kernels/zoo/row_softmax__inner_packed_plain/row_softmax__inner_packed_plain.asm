{% if n < 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set wide = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // (2 ** bit)) % 2 %}    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro table(addr) %}
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ addr }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR12 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; DEC LR4 1 ;;
{{ number('LR13', in0_d2) }}
{{ number('LR8', 50462976) }}
{{ number('LR9', 117835012) }}
    SET LR10 LR8 ; SET LR11 LR9 ;;
packed_row:
    SET LR0 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    SET LR7 LR3 ;;
    INC.MODP2 LR7 CR0 4 ;;
    SUB LR6 LR3 LR7 ;;
    ADDB LRD8 LR7 ;;
{% for i in range((n + 7) // 8) %}
    MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 0{% if not loop.first %} ; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
{% endfor %}
{% if n > 8 %}
    ADDBI LRD8 -{{ ((n + 7) // 8 - 1) * 8 }} ; ADDBI LRD10 -{{ ((n + 7) // 8 - 1) * 8 }} ;;
{% endif %}
    SUB LR7 LR0 LR7 ;;
    ADDB LRD8 LR7 ;;
    SET LR1 CR0 ;;
    INC LR1 2 ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    SET LR1 CR1 ; MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
{{ table(cr.lut_exp2) }}
    MULT.VE LR0 {{ cr.shared }} 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ;;
    SET LR1 CR0 ;;
    MULT.EE LR15 {{ cr.shared }} 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; INC LR1 3 ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ wide }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{{ table(cr.lut_reciprocal) }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ tail }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ wide }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ tail }} {{ wide }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    INC LR3 {{ n }} ; INC LR12 1 ; INC LR5 1 ;;
    SET LR6 CR0 ;;
    INC LR6 {{ (128 // n) * n }} ;;
    BLT.S LR3 LR6 packed_no_wrap ;;
    SET LR3 CR0 ; INC LR2 1 ;;
packed_no_wrap:
    BNE LR12 LR13 packed_next ;;
    SET LR12 CR0 ; BEQ LR3 CR0 packed_next ;;
    SET LR3 CR0 ; INC LR2 1 ;;
packed_next:
    BLT.S LR5 {{ cr.M }} packed_row ;;
    HALT ;;
{% else %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% macro lut(table, extra='', open=false) %}
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
{% endfor %}
{% if not open %}    SET LR0 CR0 {{ extra }} ;;{% endif %}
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
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR8 {{ cr.K }} ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; INC LR13 128 ; DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ; SET LR10 LR13 ; SET LR11 LR13 ;;
    SUB LR5 LR7 CR1 ; INC LR10 128 ; INC LR11 128 ;;
{% if n < 128 %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; INC LR11 128 ; B single_start ;;
{% else %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; INC LR11 128 ; BNE LR7 CR0 dispatch_single ;;
    BEQ {{ cr.tail }} {{ cr.full }} pair_start ;;
    B batch_partial_start ;;
dispatch_single:
    BEQ LR8 CR0 single_start ;;
{% if n == 512 %}
    B four_batch ;;
{% else %}
    B generic_row ;;
{% endif %}
{% endif %}
{% macro exp_store(ds, load='', first_load='', second_load='', with_lut=true) %}
{% if with_lut %}{{ lut(cr.lut_exp2) }}{% endif %}
{# Two dyadic terms approximate log2(e)/2 with relative error below 5e-5. #}
{% for index in ['LR0','LR13'] %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST {{ first_load }}{% endif %} ;;
    MULT.RC.VE {{ index }} LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {{ load }}{% else %} {{ second_load }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% set act = 'relu' if act_out0 | default('identity') == 'identity' else act_out0 %}
{% macro store(ds, slot, extra='', fmt=root) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
{% macro sum_recip(ds, slot, first, extra='', offset='LR0', fmt=root, with_lut=true) %}
{% if with_lut %}{{ lut(cr.lut_reciprocal) }}{% endif %}
    MULT.RC.VS {{ slot }} 0 LR0 {{ ds }} {{ fmt }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ fmt }} {{ cr.tmp }} {{ offset }} {{ extra }} ;;
{% endmacro %}

{% macro scale(ds, root_slot, exp_slot, extra='', fmt=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.shared }} {{ exp_slot }} {{ extra }} ;;
{% endmacro %}
{% if n >= 128 %}
{# Batch two-chunk rows so both lookup tables are amortized across rows. #}
batch_partial_start:
{% if n == 512 %}
    B generic_row ;;
{% else %}
    SET LR9 CR0 ; SET LR5 CR0 ; DEC LR4 1 ;;
    INC LR9 30 ; INC LR5 27 ;;
    BLT.S {{ cr.M }} LR9 batch_partial_fallback ;;
    SET LR9 {{ cr.M }} ;;
    DEC LR9 28 ;;
batch_partial_batch:
{{ lut(cr.lut_exp2, open=true) }}
    SET LR3 CR0 ; SET LR1 CR1 ; SET LR0 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ; DEC LR3 1 ;;
{% macro batch_partial_exp(next_row) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R1 LR12 {{ cr.in0 }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; ADD LR2 LR2 {{ cr.K }} ;;
{% for ds in [full, tail] %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% endif %} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ; INC LR3 1 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% elif next_row %}; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% for i in range(15) %}{{ batch_partial_exp(not loop.last) }}{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ;;
{% macro batch_partial_norm(next_row) %}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11 ; INC LR3 1 ;;
    MULT.RC.VS LR11 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.shared }} LR0 ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ root }} {{ cr.shared }} LR1 ; LD.MULT R0 LR0 {{ cr.shared }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.shared }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {% if next_row %}; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ; BLT.S LR3 LR5 batch_partial_norm_loop{% endif %} ;;
{% endmacro %}
batch_partial_norm_loop:
{{ batch_partial_norm(true) }}
{{ batch_partial_norm(false) }}
    BLT.S LR2 LR9 batch_partial_batch ;;
    BEQ LR2 {{ cr.M }} batch_partial_done ; SET LR2 {{ cr.M }} ; SET LR4 {{ cr.M }} ;;
    DEC LR2 30 ; DEC LR4 31 ; B batch_partial_batch ;;
batch_partial_fallback:
    B generic_row ;;
batch_partial_done:
    HALT ;;
{% endif %}

{% if n == 512 %}
four_batch:
    SET LR14 LR2 ; SET LR3 CR0 ; SET LR1 CR1 ;;
    DEC LR3 1 ; SET LR9 {{ cr.M }} ;;
    SUB LR9 LR9 {{ cr.K }} ;;
{{ lut(cr.lut_exp2) }}
four_exp_row:
    SET LR4 LR2 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR4 LR2 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% for i in range(4) %}
{{ exp_store(full, '; INC LR3 1' ~ (' ; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1' if not loop.last else ' ; ADD LR2 LR2 ' ~ cr.K ~ ' ; BLT.S LR2 LR9 four_exp_row'), with_lut=false) }}
{% endfor %}
    SET LR2 LR14 ; SET LR3 CR0 ; SUB LR4 LR14 CR1 ;;
    DEC LR3 1 ;;
{{ lut(cr.lut_reciprocal) }}
four_sum_row:
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
{% for i in range(4) %}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} {% if not loop.last %}; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1{% else %}; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR3 LR3 {{ cr.K }} ;;
{% for i in range(4) %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.shared }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.shared }} ;;
{{ store(full, 'LR0', '; ADD LR2 LR2 ' ~ cr.K ~ ' ; BLT.S LR2 LR9 four_sum_row' if loop.last else '') }}
{% endfor %}
    HALT ;;
{% endif %}

generic_row:
{% set label = 'generic' %}
    SET LR4 LR2 ;;
{{ clear() }}
    ADD LR9 LR2 LR8 ; DEC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; DEC LR9 1 ; BEQ LR8 CR0 {{ label }}_max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BEQ LR4 LR9 {{ label }}_max_tail ;;
{{ label }}_max_next:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR4 LR9 {{ label }}_max_next ;;
{{ label }}_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ;;
    B {{ label }}_max_ready ;;
{{ label }}_max_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
{{ label }}_max_ready:
    SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    SUB LR4 LR2 CR1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SUB LR3 LR0 CR1 ;;
{# One exp2 table serves the full chunks and the tail. #}
{{ lut(cr.lut_exp2, '; BEQ LR8 CR0 ' ~ label ~ '_exp_tail') }}
{{ label }}_exp_loop:
{% if 1 < (n + 127) // 128 <= 32 %}
{% for i in range((n + 127) // 128 - 1) %}
{{ exp_store(full, '; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1 ; INC LR3 1', with_lut=false) }}
{% endfor %}
{% else %}
{{ exp_store(full, '; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR5 ' ~ label ~ '_exp_loop', with_lut=false) }}
{% endif %}
{{ label }}_exp_tail:
{{ exp_store(tail, '; INC LR3 1', with_lut=false) }}
{{ label }}_exp_ready:

{# Square the roots and take the reciprocal of their row sum. #}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ; SET LR3 CR0 ; BEQ LR8 CR0 {{ label }}_sum_tail ;;
{{ label }}_sum_loop:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BLT.S LR3 LR7 {{ label }}_sum_loop ;;
{{ label }}_sum_tail:
{{ sum_recip(tail, 'LR0', false) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR4 LR2 CR1 ; SET LR3 CR0 ;;

    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; BEQ LR8 CR0 {{ label }}_normalize_tail ;;
{{ label }}_normalize_loop:
{% macro normalize(ds, next_label='') %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.shared }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.shared }}{% if not next_label %} ; ADD LR2 LR2 {{ cr.K }}{% endif %} ;;
{{ store(ds, 'LR0', '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; INC LR3 1 ; BLT.S LR3 LR7 ' ~ next_label if next_label else '; BLT.S LR2 ' ~ cr.M ~ ' generic_row') }}
{% endmacro %}
{{ normalize(full, label ~ '_normalize_loop') }}
{{ label }}_normalize_tail:
{{ normalize(tail) }}
    HALT ;;

pair_start:
    SET LR15 CR0 ; INC LR15 140 ;;
    INC LR15 140 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; SET LR1 CR1 ; BEQ {{ q }} LR15 fast_init ;;
square_setup:
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% macro scale(ds, root_slot, exp_slot, extra='', fmt=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.shared }} {{ exp_slot }} {{ extra }} ;;
{% endmacro %}
{% macro pair_max() %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endmacro %}
pair_square_row:
{{ pair_max() }}
{{ lut(cr.lut_exp2) }}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
{{ sum_recip(full, 'LR11', false, '; SUB LR4 LR2 CR1 ; ADD LR2 LR2 ' ~ cr.K) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(full, 'LR10', 'LR0') }}
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.shared) }}
{{ store(full, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.shared ~ ' ; BEQ LR2 ' ~ cr.M ~ ' pair_square_last') }}
{{ store(full, 'LR11', '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; B pair_square_row') }}
pair_square_last:
{{ store(full, 'LR11') }}
    HALT ;;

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
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.shared }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT R0 LR0 {{ cr.shared }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }} ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.in0 }} ; BEQ LR2 LR9 pair_direct_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro direct_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.roots }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.shared }} LR14 ;;
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.roots, fmt=direct_q) }}
{{ store(full, 'LR14', '; LD.MULT R0 LR1 ' ~ cr.shared, direct_q) }}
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
    SET LR9 {{ cr.M }} ; SET LR1 CR1 ;;
    DEC LR4 1 ; DEC LR9 1 ; BEQ LR9 CR1 single_last ;;
{% macro single_max(extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 {{ extra }} ;;
{% endmacro %}
{% macro single_exp(extra='', prefetch='') %}
{{ single_max() }}
{{ exp_store(tail, extra, '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', prefetch) }}
{% endmacro %}
single_row:
{# Interleave two short rows so their root, reciprocal and scaled-root loads
   can issue alongside arithmetic for the other row. #}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
{{ single_exp('; LD.MULT R0 LR2 ' ~ cr.in0) }}
{{ single_max('; SET LR3 CR1') }}
{{ exp_store(tail, '', '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', '; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR10', with_lut=false) }}
{{ sum_recip(tail, 'LR10', true, '; LD.MULT.CYCLIC LR1 ' ~ cr.roots ~ ' LR11') }}
{{ sum_recip(tail, 'LR11', true, '; LD.MULT R1 LR0 ' ~ cr.tmp, 'LR1', with_lut=false) }}
{{ scale(tail, 'LR10', 'LR0', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
{{ scale(tail, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.shared) }}
{{ store(tail, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.shared) }}
{{ store(tail, 'LR11', '; BLT.S LR2 LR9 single_row') }}
    BEQ LR2 {{ cr.M }} single_done ;;
single_last:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
{{ single_exp() }}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ;;
{{ sum_recip(tail, 'LR10', true) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(tail, 'LR10', 'LR0') }}
    LD.MULT R0 LR0 {{ cr.shared }} ;;
{{ store(tail, 'LR10') }}
single_done:
    HALT ;;

{% if false %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // (2 ** bit)) % 2 %}    INC {{ reg }} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
{% macro pack_items(count) %}
{% for i in range(count) %}
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
    SET LR7 LR13 ; LD.MULT.CYCLIC LR8 {{ cr.exps }} LR0 ;;
{% if i*n %}    ADDBI LRD6 {{ i*n }} ;; {% endif %}
{% if n // 8 %}
{% for j in range(n // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 0{% if loop.first %} ; INC LR8 1{% else %} ; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% endif %}
{% if n % 8 %}
    ADDBI LRD4 {{ n % 8 if n // 8 else 256 - (8 - n % 8) }} ; ADDBI LRD6 {{ n % 8 if n // 8 else 256 - (8 - n % 8) }}{% if not n // 8 %} ; INC LR8 1{% endif %} ; MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 {{ 8-n%8 }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endmacro %}
pack_start:
{{ number('LR12',50462976) }}
{{ number('LR13',117835012) }}
{{ number('LR11',out0_d0*out0_d1) }}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 12 ;;
    DEC LR9 1 ;;
pack_channel:
{% set p = 128 // n %}
{% if out0_d2 // p %}
{{ number('LR10',out0_d2 // p) }}
pack_group:
{{ pack_items(p) }}
    DEC LR10 1 ; BNE LR10 CR1 pack_group ;;
{% endif %}
{% if out0_d2 % p %}{{ pack_items(out0_d2 % p) }}{% endif %}
    DEC LR11 1 ; BNE LR11 CR1 pack_channel ;;
    HALT ;;
{% endif %}
{% endif %}
