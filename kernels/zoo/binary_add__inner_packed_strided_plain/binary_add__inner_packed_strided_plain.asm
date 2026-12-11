{# Gather the strided input in output order and add the matching packed row. #}
{% macro store(mask) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
{% endmacro %}
{% set fast = (out0_d0 * out0_d1) % 128 == 0 and (in0_d1 * in0_d2) % 128 == 0 and (out0_d0 * out0_d1) // 128 < 256 %}
{% set padded = (in0_d1 * in0_d2) % 128 != 0 %}
{% macro gather(prefetch=false) %}
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR9 1 {% if prefetch %}; INC LR8 {{ (out0_d0 * out0_d1) // 128 }} ; LD.MULT R0 LR8 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    INC LR13 128 ;;
batch:
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR6 CR0 ;;
item:
    SET LR7 LR4 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% if fast %}
    B address ;;
element:
    BEQ LR9 LR10 last_element ;;
    {{ gather(true) }}
    INC LR2 1 ;;
    BLT.S LR2 LR13 continue_fast ;;
    {{ store('CR15.L') }}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
continue_fast:
    B element ;;
last_element:
    {{ gather() }}
    B finish_element ;;
address:
{% else %}
element:
{% endif %}
{% if padded %}
    SET LR10 LR7 ; SET LR8 CR0 ;;
source_batch:
    BLT.S LR7 LR11 source_row ;;
    SUB LR7 LR7 LR11 ; ADD LR8 LR8 LR12 ; B source_batch ;;
source_row:
{% endif %}
    BLT.S LR7 LR13 load ;;
carry:
    SUB LR7 LR7 LR13 ; INC LR8 1 ;;
    BGE.S LR7 LR13 carry ;;
load:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% if fast %}
    B element ;;
finish_element:
{% else %}
    {{ gather() }}
{% endif %}
    INC LR2 1 {% if padded %}; ADD LR7 LR10 {{ cr.input_step }}{% elif not fast %}; ADD LR7 LR7 {{ cr.input_step }}{% endif %} ;;
    BLT.S LR2 LR13 not_full ;;
    {{ store('CR15.L') }}
not_full:
    BLT.S LR9 {{ cr.width }} element ;;
    ADD LR4 LR4 {{ cr.batches }} ; INC LR5 1 ; INC LR6 1 ;;
    BEQ LR5 {{ cr.items }} batch_end ;;
    {% if out0_d2 % 8 %}
    BLT.S LR6 LR15 item ;;
    BEQ LR2 CR0 group_end ;;
    {{ store(cr.tail ~ '.L') }}
group_end:
    SET LR6 CR0 ;;
    {% endif %}
    B item ;;
batch_end:
    BEQ LR2 CR0 batch_padding ;;
    {{ store(cr.batch_tail ~ '.L') }}
batch_padding:
{% if out0_d1 % 16 %}
    ADD LR8 LR1 LR14 ;;
padding:
    BEQ LR1 LR8 next_batch ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B padding ;;
next_batch:
{% endif %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
