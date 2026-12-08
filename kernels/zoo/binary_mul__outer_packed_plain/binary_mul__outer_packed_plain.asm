{% macro half(index, dest) %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on {{ dest }} ;
{% endmacro %}
{# An all-zero NX8 row decodes to tiny values. Remove that baseline before
   re-encoding each coefficient phase so those values do not grow. #}
{% macro save_phase(store) %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.phase }} {{ store }} ;
{% endmacro %}
{% macro product(index, ds) %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; LD.MULT R0 LR15 {{ cr.in0 }} ; INC LR14 1 ; INC LR15 1 ;
{% endmacro %}
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ; BNE LR12 {{ cr.inner }} plain ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.phase }} LR3 ;;

{# Phase 1 has two contiguous halves. Its middle 64 lanes supply the
   coefficient wraparound needed by phases 0 and 2, with no padding arithmetic. #}
    {{ half('LR4', 'LR0') | trim }} LD.MULT.CYCLIC LR3 {{ cr.phase }} LR11 ;;
    {{ half('LR0', 'LR2') | trim }} ;;
    {{ save_phase('LR1') | trim }} ;;
    {{ half('LR0', 'LR0') | trim }} LD.MULT.CYCLIC LR1 {{ cr.phase }} LR9 ;;
    {{ half('LR5', 'LR2') | trim }} ;;
    {{ save_phase('LR0') | trim }} ;;
    {{ half('LR5', 'LR0') | trim }} LD.MULT.CYCLIC LR0 {{ cr.phase }} LR10 ;;
    {{ half('LR4', 'LR2') | trim }} ;;
    {{ save_phase('LR2') | trim }} LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.phase }} LR11 ;;

{% set rem = in0_d3 % 4 %}
{% set phases = ['LR10', 'LR9', 'LR11'] %}
packed_loop:
{% if in0_d3 >= 4 %}
    {{ product(phases[0], cr.full) | trim }} ;;
    {{ product(phases[1], cr.full) | trim }} ;;
    {{ product(phases[2], cr.full) | trim }} INC LR13 1 ; BLT.S LR13 {{ cr.trip_end }} packed_loop ;;
{% endif %}
{% if rem %}
{% for i in range(rem) %}
    {{ product(phases[i], cr.tail if loop.last else cr.full) | trim }} {% if loop.last %}SET LR13 CR0 ; BLT.S LR15 {{ cr.last }} packed_loop {% endif %};;
{% endfor %}
{% else %}
    SET LR13 CR0 ; BLT.S LR15 {{ cr.last }} packed_loop ;;
{% endif %}
    HALT ;;

plain:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
plain_loop:
    {{ product('LR0', cr.valid) | trim }} BLT.S LR15 {{ cr.last }} plain_loop ;;
    HALT ;;
