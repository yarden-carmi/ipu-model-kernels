{% set full = cr.ds_pair ~ '.L' %}
{% set tail = cr.input_masks ~ '.L' %}
{% set scalar = cr.input_masks ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set wide = cr.qf_work ~ '.L' %}
{% macro ve(c, q) %}MULT.VE LR0 {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro ee(i, c, q) %}MULT.EE {{ i }} {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro reduce_chunk(op, ds) %}
    {{ ve('CR1', qi if op.startswith('MAX') else wide) }} ; AGG.{{ op }} LR0 {{ ds }} ; BEQ CR0 CR0 {{ 'max_done' if op.startswith('MAX') and ds == tail else 'sum_done' if ds == tail else 'max_next' if op.startswith('MAX') else 'sum_next' }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    INC LR9 128 ;;
    SET LR5 CR1 ; {{ ve('CR0', qi) }} ; ACC.ADD.FIRST ;;
    INC LR5 2 ;;
    ACTIVATE.QUANTIZE exp2 {{ scalar }} {{ qi }} {{ cr.work }} LR5 ;;
batch:
    SET LR3 CR0 ;;
tile:
    SET LR10 LR11 ; SET LR4 CR0 ;;
    INC LR10 37 ;;
row:
    # The accepted max-first pass now reduces across the input's lanes.
    SET LR5 LR1 ; SET LR6 CR1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR5 1 ; BEQ LR6 LR11 max_first_tail ;;
    {{ reduce_chunk('MAX.FIRST', full) }}
max_next:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR6 1 ;;
    INC LR5 1 ; BEQ LR6 LR11 max_tail ;;
    {{ reduce_chunk('MAX', full) }}
max_first_tail:
    {{ reduce_chunk('MAX.FIRST', tail) }}
max_tail:
    {{ reduce_chunk('MAX', tail) }}
max_done:
    # NX8 represents only finite inputs, so no infinite shift is possible.
    ACTIVATE.QUANTIZE identity {{ scalar }} {{ qi }} {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; SET LR5 LR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 37 ; SET LR8 CR1 ;;
exp_next:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR6 1 ;;
    {{ ee('LR9', cr.log2e, qi) }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    {{ ve(cr.log2e, qi) }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ wide }} {{ cr.work }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.work }} ;;
    {{ ve('CR1', wide) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ wide }} {{ cr.work }} LR7 ;;
    INC LR7 1 ; BLT.S LR6 LR11 exp_next ;;
    SET LR1 LR5 ; SET LR5 CR0 ; SET LR6 CR1 ;;
    INC LR5 37 ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    INC LR5 1 ; BEQ LR6 LR11 sum_first_tail ;;
    {{ reduce_chunk('SUM.FIRST', full) }}
sum_next:
    LD.MULT R0 LR5 {{ cr.work }} ; INC LR6 1 ;;
    INC LR5 1 ; BEQ LR6 LR11 sum_tail ;;
    {{ reduce_chunk('SUM', full) }}
sum_first_tail:
    {{ reduce_chunk('SUM.FIRST', tail) }}
sum_tail:
    {{ reduce_chunk('SUM', tail) }}
sum_done:
    SET LR5 CR1 ;;
    INC LR5 2 ;;
    LD.MULT R1 LR5 {{ cr.work }} ;;
    SET LR7 CR1 ; SET LR5 CR1 ; SET LR6 CR1 ;;
    INC LR7 1 ; SET LR8 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ scalar }} {{ qi }} {{ cr.work }} LR7 ; INC LR8 4 ;;

    # Retain the accepted piecewise quadratic for ln(sum), in wide scratch.
log_next:
    LD.MULT R0 LR7 {{ cr.work }} ;;
    {{ ee('LR9', cr.two, qi) }} ; ACC.ADD.FIRST ;;
    {{ ve('CR1', qi) }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ scalar }} {{ qi }} {{ cr.work }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ee('LR9', 'CR1', qi) }} ; ACC.ADD.FIRST ;;
    {{ ve('CR1', qi) }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ scalar }} {{ qi }} {{ cr.work }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ee('LR9', cr.log_a, qi) }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    {{ ve(cr.log_b, qi) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ scalar }} {{ qi }} {{ cr.work }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ scalar }} {{ qi }} {{ cr.work }} LR8 ;;
    ADD LR6 LR6 LR6 ; INC LR8 1 ;;
    BGE.S LR6 LR12 log_done ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    {{ ve(cr.half, qi) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ scalar }} {{ qi }} {{ cr.work }} LR7 ;;
    BEQ CR0 CR0 log_next ;;
log_done:
    LD.MULT R1 LR0 {{ cr.work }} ;;
    {{ ee('LR9', 'CR1', qi) }} ; ACC.ADD.FIRST ; SET LR5 CR1 ;;
    INC LR5 4 ;;
finish:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    INC LR5 1 ;;
    {{ ve('CR1', qi) }} ; ACC.ADD ; BLT.S LR5 LR8 finish ;;
    ACTIVATE.QUANTIZE identity {{ scalar }} {{ qi }} {{ cr.work }} LR10 ;;
    INC LR10 1 ; INC LR4 1 ; INC LR3 1 ;;
    BEQ LR3 LR13 pack ;;
    BLT.S LR4 LR9 row ;;
pack:
    SET LR5 LR11 ; SET LR4 CR0 ;;
    INC LR5 37 ;;
pack_next:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ve('CR1', qi) }} ; AGG.SUM.FIRST LR4 {{ scalar }} ; INC LR5 1 ;;
    INC LR4 1 ; BLT.S LR5 LR10 pack_next ;;
    BEQ LR3 LR13 final_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BEQ CR0 CR0 tile ;;
final_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR15 1 ;;
    BLT.S LR15 LR14 batch ;;
    HALT ;;
