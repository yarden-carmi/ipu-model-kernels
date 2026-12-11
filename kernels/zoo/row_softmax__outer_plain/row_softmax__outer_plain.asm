{% if true %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro lut(table) %}
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR15 ; INC LR15 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR1 CR0 ;;
plane_new:
    SET LR3 CR0 ; SET LR5 CR0 ;;
row_new:
    SET LR8 LR1 ; SET LR10 {{ cr.scratch_qf }}.H ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX.FIRST LR0 {{ one }} ; ADD LR8 LR8 {{ cr.stride }}.L ; DEC LR10 1 ;;
    BEQ LR10 CR0 max_done_new ;;
max_loop_new:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ one }} {{ q }} ; AGG.MAX LR0 {{ one }} ; ADD LR8 LR8 {{ cr.stride }}.L ; DEC LR10 1 ; BNE LR10 CR0 max_loop_new ;;
max_done_new:
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
{{ lut(cr.lut_exp2) }}
    SET LR8 LR1 ; SET LR7 CR1 ;;
{% for chunk in range((n + 127) // 128) %}
{% set width = [128, n - chunk * 128] | min %}
    SET LR6 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR6 1{% if width > 1 %} ; INC LR10 {{ width - 1 }}{% endif %} ;;
{% if width > 1 %}
gather_new_{{ chunk }}:
    MULT.EE LR3 {{ cr.log2e }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.stride }}.L ; INC LR6 1 ; DEC LR10 1 ; BNE LR10 CR0 gather_new_{{ chunk }} ;;
{% endif %}
    MULT.EE LR3 {{ cr.log2e }} 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; LD.MULT R0 LR0 {{ cr.tmp }} ; INC LR6 1 ; ADD LR8 LR8 {{ cr.stride }}.L ;;
    MULT.EE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail if loop.last else full }} {{ root }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR7 1{% endif %} ;;
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR8 CR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    BEQ LR8 LR7 sum_tail_new ;;
sum_new:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; INC LR8 1 ; BLT.S LR8 LR7 sum_new ;;
sum_tail_new:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR8 CR1 ;;
{% macro normalize(ds) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; INC LR8 1 ;;
{% endmacro %}
    BEQ LR8 LR7 norm_tail_new ;;
norm_new:
{{ normalize(full) }}
    BLT.S LR8 LR7 norm_new ;;
norm_tail_new:
{{ normalize(tail) }}
    INC LR5 1 ; INC LR3 1 ;;
    BEQ LR5 {{ cr.stride }}.H plane_done_new ;;
    BLT.S LR3 LR12 row_new ;;
    SET LR3 CR0 ; INC LR1 1 ; B row_new ;;
plane_done_new:
    BEQ LR14 CR1 done_new ;;
    DEC LR14 1 ; ADD LR1 LR1 {{ cr.plane_stride }} ;;
{% if in0_d2 >= 128 %}
    DEC LR1 {{ (in0_d2 - 1) // 128 }} ;;
{% endif %}
    B plane_new ;;
done_new:
    HALT ;;
{% elif n < 128 %}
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
    SET LR0 CR0 ;;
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
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ;;
    SET LR1 CR0 ;;
    MULT.EE LR15 {{ cr.log2e }} 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; INC LR1 3 ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ wide }} {{ cr.tmp }} LR1 ;;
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
{% macro lut_loads(table, extra='') %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 {{ extra }} ;;
{% endmacro %}
{% macro lut(table, extra='') %}
    DEC LR0 1 ;;
{{ lut_loads(table, extra) }}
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
{% if n <= 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 255 ; INC LR11 255 ;;
    INC LR10 1 ; INC LR11 129 ; B single_init ;;
{% else %}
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
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; INC LR11 128 ; BNE LR7 CR0 dispatch_single ;;
    BEQ {{ cr.tail }} {{ cr.full }} pair_start ;;
    B partial_pair_batch ;;
dispatch_single:
    BEQ LR8 CR0 single_init ;;
    B generic_row ;;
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
{% macro sum_recip(ds, slot, first, extra='', offset='LR0', fmt=root) %}
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VS {{ slot }} 0 LR0 {{ ds }} {{ fmt }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ fmt }} {{ cr.tmp }} {{ offset }} {{ extra }} ;;
{% endmacro %}

{# Keep the plain two-chunk layout and share both LUT loads across a batch. #}
partial_pair_batch:
    SET LR14 LR2 ; SET LR3 CR0 ; SET LR12 {{ cr.M }} ;;
    SET LR9 LR2 ;;
    INC LR9 63 ;;
    BLT.S LR12 LR9 partial_exp_setup ;;
    SET LR12 LR9 ;;
partial_exp_setup:
    SET LR1 CR1 ; ADD LR5 LR2 CR1 ;;
{{ lut(cr.lut_exp2) }}
partial_exp_row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{{ exp_store(full, '; LD.MULT R0 LR5 ' ~ cr.in0, '; LD.MULT R1 LR1 ' ~ cr.tmp, with_lut=false) }}
    INC LR3 1 ;;
{{ exp_store(tail, '; INC LR2 2 ; INC LR5 2', with_lut=false) }}
    INC LR3 1 ; BLT.S LR2 LR12 partial_exp_row ;;
    SUB LR3 LR0 CR1 ; SUB LR4 LR14 CR1 ; SET LR2 LR14 ;;
{{ lut(cr.lut_reciprocal) }}
partial_norm_row:
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11 ; INC LR3 1 ;;
    MULT.RC.VS LR11 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ root }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ store(full, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.tmp) }}
{{ store(tail, 'LR11', '; INC LR2 2') }}
    BLT.S LR2 LR12 partial_norm_row ;;
    BLT.S LR2 {{ cr.M }} partial_pair_batch ;;
    B transpose_output ;;

{# Store exponentials directly with an independent unsigned scalar. #}
{% set wide = cr.scratch_qf ~ '.H' %}
batch_init:
    SET LR9 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    INC LR9 8 ; INC LR12 9 ; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR12 ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR13 ; SET LR6 LR9 ;;
    SET LR12 CR0 ; SET LR1 CR1 ;;
    INC LR12 9 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ wide }} {{ cr.tmp }} LR12 ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR11 ;;
{% macro batch_exp(ds, extra='', early='') %}
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST {{ early }} ;;
    MULT.EE LR13 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ wide }} {{ cr.roots }} LR3 {{ extra }} ;;
{% endmacro %}
{% macro batch_exp_tail(extra) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ wide }} {{ cr.roots }} LR3 {{ extra }} ;;
{% endmacro %}
{% macro batch_norm(ds, extra='', branch='') %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ wide }} ; ACC.ADD.FIRST {{ extra }} ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ wide }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ branch }} ;;
{% endmacro %}
{# Share the lookup tables across up to 32 complete rows. LR10 is the
   last row's input offset, clamped for the final batch. #}
batch_check:
    SET LR9 {{ cr.K }} ; SET LR10 {{ cr.M }} ;;
    ADD LR9 LR9 LR9 ; SUB LR10 LR10 {{ cr.K }} ;;
    ADD LR9 LR9 LR9 ;;
    ADD LR9 LR9 LR9 ;;
    ADD LR9 LR9 LR9 ;;
    ADD LR9 LR9 LR9 ;;
    SUB LR9 LR9 {{ cr.K }} ;;
    ADD LR9 LR2 LR9 ;;
    BLT.S LR10 LR9 batch_begin ;;
    SET LR10 LR9 ;;
batch_begin:
    SET LR14 LR2 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{{ lut(cr.lut_exp2) }}
batch_exp_row:
    ADD LR9 LR2 LR8 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR4 LR2 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BGE.S LR4 LR9 batch_max_tail ;;
batch_max_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR4 LR9 batch_max_loop ;;
batch_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR4 LR2 CR1 ; SUB LR3 LR15 CR1 ; ADD LR9 LR15 LR5 ;;
{{ batch_exp(full, '; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1 ; INC LR3 1 ; BGE.S LR3 LR9 batch_exp_last', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
batch_exp_loop:
{{ batch_exp(full, '; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR9 batch_exp_loop') }}
batch_exp_last:
{{ batch_exp(tail, '; INC LR3 1 ; ADD LR2 LR2 ' ~ cr.K ~ ' ; ADD LR15 LR15 ' ~ cr.K ~ ' ; BLT.S LR2 LR10 batch_exp_row') }}
    SET LR2 LR14 ; SET LR15 CR0 ; SET LR3 CR1 ;;
{{ lut(cr.lut_reciprocal, '; LD.MULT.CYCLIC LR15 ' ~ cr.roots ~ ' LR0 ; SET LR9 LR8') }}
batch_sum_row:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
    BLT.S LR9 LR3 batch_sum_tail ;;
batch_sum_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ wide }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BGE.S LR9 LR3 batch_sum_loop ;;
batch_sum_tail:
    MULT.RC.VE LR0 CR1 0 LR0 {{ tail }} {{ wide }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ wide }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR15 {{ cr.roots }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR4 LR2 CR1 ; ADD LR3 LR15 CR1 ;;
batch_norm_loop:
{{ batch_norm(full, '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; INC LR3 1', '; BGE.S LR9 LR3 batch_norm_loop') }}
{# Prefetch the next sum's first chunk. The scratch guard row makes this
   load safe even at the end of a full batch. #}
{{ batch_norm(tail, '; ADD LR9 LR9 ' ~ cr.K, '; ADD LR2 LR2 ' ~ cr.K ~ ' ; ADD LR15 LR15 ' ~ cr.K ~ ' ; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; BLT.S LR2 LR10 batch_sum_row') }}
    BLT.S LR2 {{ cr.M }} batch_check ;;
    B transpose_output ;;
single_init:
    SET LR12 CR0 ;;
    INC LR12 9 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ wide }} {{ cr.tmp }} LR12 ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR11 ;;
single_batch:
    SET LR14 LR2 ; SET LR12 {{ cr.M }} ; SET LR9 LR2 ;;
    INC LR9 255 ;;
    INC LR9 255 ;;
    INC LR9 2 ;;
    BLT.S LR12 LR9 single_batch_setup ;;
    SET LR12 LR9 ;;
single_batch_setup:
    SET LR3 CR0 ; SET LR1 CR1 ; SUB LR9 LR12 CR1 ;;
    SUB LR5 LR9 CR1 ;;
{{ lut(cr.lut_exp2, '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; BEQ LR2 LR9 single_batch_exp_last') }}
single_batch_exp:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ;;
{{ batch_exp(tail, '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR2 1 ; INC LR3 1 ; BLT.S LR2 LR5 single_batch_exp', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
single_batch_exp_last:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ;;
{{ batch_exp(tail, '; INC LR2 1 ; INC LR3 1', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
    SET LR2 LR14 ; SET LR3 CR0 ; SUB LR4 LR14 CR1 ;;
{% if rows >= 4 and rows % 2 == 0 %}
{{ lut(cr.lut_reciprocal, '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR10 ; INC LR3 1') }}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11 ; INC LR3 1 ; SUB LR5 LR9 CR1 ;;
    DEC LR5 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ wide }} {{ cr.tmp }} LR0 ;;
single_pipeline:
    MULT.RC.VE LR11 CR1 0 LR0 {{ tail }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ wide }} {{ cr.tmp }} LR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ tail }} {{ wide }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ tail }} {{ wide }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ wide }} {{ cr.tmp }} LR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ tail }} {{ wide }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ tail }} {{ wide }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11 ; INC LR3 1 ; BLT.S LR2 LR5 single_pipeline ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ tail }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ wide }} {{ cr.tmp }} LR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ tail }} {{ wide }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ tail }} {{ wide }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR2 1 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ tail }} {{ wide }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ tail }} {{ wide }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.M }} single_batch ;;
    B transpose_output ;;
{% else %}
{{ lut(cr.lut_reciprocal, '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR10 ; INC LR3 1') }}
single_batch_norm:
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ wide }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ tail }} {{ wide }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR9 single_batch_norm ;;
    BLT.S LR2 {{ cr.M }} single_batch ;;
    B transpose_output ;;
{% endif %}
generic_row:
{% set label = 'generic' %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR1 CR1 ; ADD LR9 LR2 LR8 ; SUB LR4 LR2 CR1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; DEC LR9 1 ; BEQ LR8 CR0 {{ label }}_max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BEQ LR4 LR9 {{ label }}_max_tail ;;
{{ label }}_max_next:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR4 LR9 {{ label }}_max_next ;;
{{ label }}_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ;;
{{ label }}_max_ready:
    ACTIVATE.QUANTIZE relu {{ full }} {{ q }} {{ cr.tmp }} LR1 ; SUB LR4 LR2 CR1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SUB LR3 LR0 CR1 ; DEC LR0 1 ;;
{# One exp2 table serves the full chunks and the tail. #}
{{ lut_loads(cr.lut_exp2, '; BEQ LR8 CR0 ' ~ label ~ '_exp_tail') }}
{{ label }}_exp_loop:
{{ exp_store(full, '; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR5 ' ~ label ~ '_exp_loop', with_lut=false) }}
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
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }}{% if not next_label %} ; ADD LR2 LR2 {{ cr.K }}{% endif %} ;;
{{ store(ds, 'LR0', '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; INC LR3 1 ; BLT.S LR3 LR7 ' ~ next_label if next_label else '; BLT.S LR2 ' ~ cr.M ~ ' generic_row') }}
{% endmacro %}
{{ normalize(full, label ~ '_normalize_loop') }}
{{ label }}_normalize_tail:
{{ normalize(tail) }}
    B transpose_output ;;
{{ label }}_max_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; B {{ label }}_max_ready ;;

pair_start:
    SET LR15 CR0 ;;
    INC LR15 140 ;;
    INC LR15 140 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; SET LR1 CR1 ; BEQ {{ q }} LR15 fast_init ;;
square_setup:
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% macro scale(ds, root_slot, exp_slot, extra='', fmt=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.tmp }} {{ exp_slot }} {{ extra }} ;;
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
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.tmp) }}
{{ store(full, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.tmp ~ ' ; BEQ LR2 ' ~ cr.M ~ ' pair_square_last') }}
{{ store(full, 'LR11', '; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; B pair_square_row') }}
pair_square_last:
{{ store(full, 'LR11') }}
    B transpose_output ;;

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
    B transpose_output ;;
{% if false %}
unused_direct_row:
{# Cube the first chunk's roots, square the second's. Both reconstruct exp(x-max).
   Reduce the next row's maximum while loading this row's reciprocal. #}
{% set direct_q = root %}
{% for i in range(2) %}
    {% if loop.first %}MULT.RC.VV LR0 R0 0 LR0{% else %}MULT.VE LR0 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; INC LR3 1{% endif %} ;;
    {% if loop.first %}MULT.RC.VE LR0 LR13 0 LR0{% else %}MULT.EE LR13 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ direct_q }} {{ cr.roots }} LR3 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.in0 }}{% else %}; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10{% endif %} ;;
{% endfor %}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }} ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.in0 }} ; BEQ LR2 LR9 pair_direct_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro direct_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.roots }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR14 ;;
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.roots, fmt=direct_q) }}
{{ store(full, 'LR14', '; LD.MULT R0 LR1 ' ~ cr.tmp, direct_q) }}
{{ store(full, 'LR11', extra, direct_q) }}
{% endmacro %}
{{ direct_normalize('; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; SET LR3 CR0 ; INC LR15 2 ; BLT.S LR2 LR9 pair_direct_row') }}
    SET LR15 CR0 ; B pair_direct_row ;;
pair_direct_last:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ direct_normalize() }}
    B transpose_output ;;

{% endif %}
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

{% if false %}
single_start:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR9 {{ cr.M }} ;;
    INC LR3 11 ; DEC LR9 12 ; SET LR5 CR0 ;;
    DEC LR9 4 ; DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
unpack_loop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR6 CR0 ;;
    DEC LR6 32 ;;
{% for i in range(4) %}
    MULT.RC.VE LR6 CR1 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR3 ; INC LR3 1 ; INC LR6 32 ;{% if loop.last %} INC LR5 4 ; BLT.S LR5 LR9 unpack_loop{% endif %} ;;
{% endfor %}
    SET LR2 CR0 ;;
    INC LR2 12 ; SET LR6 CR0 ;;
    INC LR6 5 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    SET LR9 {{ cr.M }} ; SET LR1 CR1 ; DEC LR4 1 ;;
    DEC LR9 1 ; BEQ LR9 CR1 single_last ;;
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
    LD.MULT R0 LR2 {{ cr.tmp }} ; SET LR3 CR0 ;;
{{ single_exp('; LD.MULT R0 LR2 ' ~ cr.tmp) }}
{{ single_max('; SET LR3 CR1') }}
{{ exp_store(tail, '', '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', '; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR10', with_lut=false) }}
{{ sum_recip(tail, 'LR10', true, '; LD.MULT.CYCLIC LR1 ' ~ cr.roots ~ ' LR11') }}
{{ sum_recip(tail, 'LR11', true, '; LD.MULT R1 LR0 ' ~ cr.tmp, 'LR1') }}
{{ scale(tail, 'LR10', 'LR0', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
{{ scale(tail, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.tmp) }}
{{ store(tail, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.tmp) }}
{{ store(tail, 'LR11', '; BLT.S LR2 LR9 single_row') }}
    BEQ LR2 {{ cr.M }} single_done ;;
single_last:
    LD.MULT R0 LR2 {{ cr.tmp }} ; SET LR3 CR0 ;;
{{ single_exp() }}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ;;
{{ sum_recip(tail, 'LR10', true) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(tail, 'LR10', 'LR0') }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ store(tail, 'LR10') }}
single_done:
    B transpose_output ;;

{% endif %}
{# Gather the plain output into the packed-channel layout before copying it
   back.  Each gather preserves the entire accumulator except one lane. #}
{% macro integer(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // (2 ** bit)) % 2 %}    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
transpose_output:
    HALT ;;
    B transpose_outer_setup ;;
{% if false %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
{{ integer('LR2', 12 + rows) }}
    DEC LR2 1 ;;
{{ integer('LR14', out0_d2 * ((out0_d3 + 127) // 128)) }}
transpose_plane:
    SET LR11 LR1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
transpose_group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
transpose_pixel:
    SET LR8 LR11 ; SET LR9 CR0 ;;
{% if out0_d1 <= 32 %}
{% for c in range(out0_d1) %}
    LD.MULT.CYCLIC LR8 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR8 LR8 LR14 ;;
    ADDBI LRD6 1 ;;
{% endfor %}
{% else %}
{{ integer('LR15', out0_d1) }}
transpose_channel:
    LD.MULT.CYCLIC LR8 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR8 LR8 LR14 ; INC LR9 1 ;;
    ADDBI LRD6 1 ; BLT.S LR9 LR15 transpose_channel ;;
{% endif %}
    INC LR3 1 ; INC LR10 1 ;;
    ADDBI LRD4 1 ;;
{{ integer('LR15', out0_d3) }}
    BEQ LR3 LR15 transpose_store_last ;;
{{ integer('LR15', 128 * 16777216) }}
    BNE LR5 LR15 transpose_no_wrap ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR11 1 ;;
transpose_no_wrap:
{{ integer('LR15', [1, 128 // out0_d1]|max) }}
    BLT.S LR10 LR15 transpose_pixel ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.tmp }} LR2 ; INC LR2 1 ; B transpose_group ;;
transpose_store_last:
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.tmp }} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{ cr.K }} ; INC LR12 1 ;;
{{ integer('LR15', out0_d2) }}
    BLT.S LR12 LR15 transpose_plane ;;
    SET LR12 CR0 ; INC LR13 1 ;;
{{ integer('LR15', (out0_d1 - 1) * out0_d2 * ((out0_d3 + 127) // 128)) }}
    ADD LR1 LR1 LR15 ;;
{{ integer('LR15', out0_d0) }}
    BLT.S LR13 LR15 transpose_plane ;;
{{ integer('LR3', 12 + rows) }}
    DEC LR3 1 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ wide }} {{ cr.tmp }} LR0 ; SET LR15 CR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; INC LR15 128 ;;
transpose_copy:
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    MULT.VE LR15 CR1 0 LR0 {{ full }} {{ wide }} ; ACC.SUB ;;
    MULT.VE LR15 CR1 0 LR0 {{ full }} {{ wide }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S LR3 LR2 transpose_copy ;;
    HALT ;;
{% endif %}
transpose_outer_setup:
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
{{ integer('LR2', 12 + rows) }}
    DEC LR2 1 ;;
transpose_outer_plane:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{{ integer('LR10', out0_d2) }}
transpose_outer_column:
    SET LR8 LR1 ; SET LR9 CR0 ; SET LR6 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
transpose_outer_gather:
    LD.MULT.CYCLIC LR8 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR8 {{ (out0_d3 + 127) // 128 }} ; INC LR9 1 ;;
    ADDBI LRD6 1 ;;
    BLT.S LR9 LR10 transpose_outer_gather ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.tmp }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    ADDBI LRD4 1 ;;
{{ integer('LR15', out0_d3) }}
    BLT.S LR3 LR15 transpose_outer_column ;;
{{ integer('LR15', out0_d2 * ((out0_d3 + 127) // 128)) }}
    ADD LR1 LR1 LR15 ; INC LR12 1 ;;
{{ integer('LR15', out0_d0 * out0_d1) }}
    BLT.S LR12 LR15 transpose_outer_plane ;;
{{ integer('LR3', 12 + rows) }}
    DEC LR3 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
transpose_outer_copy:
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S LR3 LR2 transpose_outer_copy ;;
    HALT ;;
{% endif %}
