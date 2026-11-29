{% set q = cr.qf_in0 ~ '.L' %}
{% set qi = q %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set scalar = cr.single ~ '.H' %}
{% set act = act_out0 | default('identity') %}
{% set wide_act = 'relu' if act == 'identity' else act %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
transpose_group:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
transpose_row:
    ADD LR5 LR12 LR4 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR8 LR15 transpose_chunk ;;
    SET LR8 LR15 ;;
transpose_chunk:
    SET LR6 CR0 ; SET LR7 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 CR0 ; DEC LR8 1 ; B transpose_scatter ;;
transpose_gather:
    LD.MULT R0 LR5 CR0 ; ADDBI LRD6 1 ; DEC LR8 1 ;;
transpose_scatter:
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD6 7 ; ADD LR5 LR5 LR10 ; BNE LR8 CR0 transpose_gather ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.trans }} LR2 ; INC LR2 1 ; ADD LR8 LR12 LR11 ;;
    LD.MULT R0 LR2 {{ cr.trans }} ; ADD LR7 LR2 {{ cr.M }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.trans }} LR7 ; BLT.S LR5 LR8 transpose_tail ;;
    INC LR3 1 ; INC LR9 1 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR9 LR8 transpose_no_wrap ;;
    SET LR9 CR0 ; INC LR4 1 ;;
transpose_no_wrap:
    BLT.S LR3 LR14 transpose_row ;;
    ADD LR12 LR12 LR11 ; INC LR1 1 ;;
    BLT.S LR1 LR13 transpose_group ;;
    B transpose_done ;;
transpose_tail:
    SET LR8 LR15 ;;
    DEC LR8 128 ; B transpose_chunk ;;
transpose_done:
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}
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
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR1 ; SET LR5 CR0 ;;
{{ power(1,'LR7') }}
{{ power(4,'LR6') }}
{{ power(4,'LR5') }}
{{ power(4,'LR14') }}
{{ coefficient('LR7','LR6',7) }}
{{ coefficient('LR5','LR14',5) }}
    SET LR8 CR0 ;;
    INC LR8 8 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    SET LR14 CR0 ;;
    INC LR14 9 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR8{% endif %} ;;
{% endfor %}
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR8 {{ cr.K }} ;;
    SET LR14 CR0 ;;
    INC LR14 6 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; INC LR13 128 ; DEC LR8 1 ;;
    INC LR14 3 ;;
    SUB LR7 LR8 CR1 ; SET LR10 LR13 ; SET LR11 LR13 ;;
    SUB LR5 LR7 CR1 ; INC LR10 128 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; INC LR11 128 ; BNE LR7 CR0 dispatch_single ;;
    B pair_start ;;
dispatch_single:
    BEQ LR8 CR0 single_start ;;
{% macro exp_store(ds, load='', first_load='', second_load='') %}
{% for index in ['LR0','LR13'] %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST {{ first_load }}{% endif %} ;;
    MULT.RC.VE {{ index }} LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {{ load }}{% else %} {{ second_load }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds, slot, extra='') %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ wide_act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
{% macro sum_recip(ds, slot, extra='') %}
    MULT.RC.VS {{ slot }} 0 LR0 {{ ds }} {{ root }} ; AGG.SUM LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ scalar }} {{ root }} {{ cr.tmp }} LR0 {{ extra }} ;;
{% endmacro %}
{# Split the denominator, then refine the quantized reciprocal using its residual. #}
{% macro reciprocal_split() %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ scalar }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE reciprocal {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR11 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 LR0 0 LR0 {{ full }} {{ work }} ; ACC.SUB ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
{% endmacro %}
{% macro split_store(ds, extra='') %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.exps }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.exps }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.exps }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.exps }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ wide_act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
generic_row:
    SET LR4 LR2 ;;
{{ clear() }}
    ADD LR9 LR2 LR8 ; DEC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.trans }} ; INC LR4 1 ; DEC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.trans }} ; INC LR4 1 ; BEQ LR4 LR9 generic_max_tail ;;
generic_max_next:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.trans }} ; INC LR4 1 ; BLT.S LR4 LR9 generic_max_next ;;
generic_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ;;
    SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    SUB LR4 LR2 CR1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.MULT R0 LR4 {{ cr.trans }} ; INC LR4 1 ; SUB LR3 LR0 CR1 ;;
generic_exp_loop:
{{ exp_store(full, '; LD.MULT R0 LR4 ' ~ cr.trans ~ ' ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR5 generic_exp_loop') }}
{{ exp_store(tail, '; INC LR3 1') }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ; SET LR3 CR0 ;;
generic_sum_loop:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BLT.S LR3 LR7 generic_sum_loop ;;
{{ sum_recip(tail, 'LR0') }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR4 LR2 CR1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ;;
{% macro scale(ds, root_slot, exp_slot, extra='', work=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.exps }} {{ exp_slot }} {{ extra }} ;;
{% endmacro %}
{% macro normalize(ds, next_label='') %}
{{ scale(ds, 'LR0', 'LR0') }}
    LD.MULT R0 LR0 {{ cr.exps }}{% if not next_label %} ; ADD LR2 LR2 {{ cr.K }}{% endif %} ;;
{{ store(ds, 'LR0', '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; INC LR3 1 ; BLT.S LR3 LR7 ' ~ next_label if next_label else '; BLT.S LR2 ' ~ cr.M ~ ' generic_row') }}
{% endmacro %}
generic_normalize_loop:
{{ normalize(full, 'generic_normalize_loop') }}
{{ normalize(tail) }}
    HALT ;;
{% macro pair_exp(ds, residual, extra='', first='', second='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {{ first }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB {{ second }} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 {{ residual }} {{ cr.trans }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {{ extra }} ;;
{% endmacro %}
pair_start:
    SET LR8 LR14 ;;
    {# The unit guard bounds the transpose residual and is exact at exp2(-1). #}
pair_row:
    SET LR12 LR14 ;;
    DEC LR12 3 ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR2 {{ cr.trans }} ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; SET LR1 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.trans }} ; ADD LR5 LR2 {{ cr.M }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ scalar }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.trans }} ; ADD LR7 LR12 {{ cr.M }} ;;
{{ pair_exp(full, 'LR5', '; LD.MULT R0 LR12 ' ~ cr.trans, '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
{{ pair_exp(tail, 'LR7', '', '; INC LR3 1', '; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR10') }}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ scalar }} {{ work }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }} ;;
{{ reciprocal_split() }}
{% for slot in ['LR0','LR1'] %}
    LD.MULT.CYCLIC {{ slot }} {{ cr.roots }} LR13 ;;
    MULT.RC.VS LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ;;
{{ split_store(tail if loop.last else full, '; BLT.S LR2 ' ~ cr.M ~ ' pair_row' if loop.last else '') }}
{% endfor %}
    HALT ;;
single_start:
    SET LR1 CR1 ; SET LR9 {{ cr.M }} ; DEC LR4 1 ;;
    SET LR8 CR0 ;;
    INC LR8 8 ;;
    DEC LR9 1 ;;
{% macro short_path(label, short_qf, root) %}
{{ label }}_start:
    SET LR12 LR14 ;;
    DEC LR12 3 ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR2 {{ cr.trans }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ scalar }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ; MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ADD LR3 LR2 {{ cr.M }} ;;
    LD.MULT R0 LR3 {{ cr.trans }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ root }} {{ cr.roots }} LR0 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    SET LR3 CR0 ;;
{% for i in range(1,8) %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ root }} {{ cr.roots }} LR3 ; INC LR3 1 ;;
{% endfor %}
{% for i in range(8) %}
    SET LR3 CR0 ;;
{% if i %}    INC LR3 {{ i }} ;;
{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ;;
    MULT.RC.VS LR10 0 LR0 {{ tail }} {{ root }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ scalar }} {{ work }} {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
{{ reciprocal_split() }}
{% for i in range(8) %}
    SET LR3 CR0 ;;
{% if i %}    INC LR3 {{ i }} ;;
{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR13 ;;
    MULT.RC.VS LR13 0 LR0 {{ tail }} {{ root }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
{% endfor %}
{{ split_store(tail, '; INC LR2 1') }}
    BLT.S LR2 {{ cr.M }} {{ label }}_start ;;
    HALT ;;
{% endmacro %}
{{ short_path('short', cr.scratch_qf ~ '.H', root) }}
