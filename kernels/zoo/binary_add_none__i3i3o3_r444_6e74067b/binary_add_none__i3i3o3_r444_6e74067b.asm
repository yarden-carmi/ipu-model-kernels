{% set R = (out0_d2 * out0_d3 + 127) // 128 %}
{% set groups = out0_d0 * out0_d1 %}
{% set rem = (out0_d2 * out0_d3) % 128 %}
{% macro row(ds, ahead) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {% if ahead %}INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.neg_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if rem == 0 %}
{% if R * groups > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.row_limit }} loop ;;
{% endif %}
{{ row('CR15.L', false) }}
{% elif R == 1 %}
{% if groups > 1 %}
single_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail_ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.penultimate }} single_loop ;;
{% endif %}
{{ row(cr.tail_ds ~ '.L', false) }}
{% else %}
group:
{% if R > 1 %}
    SET LR7 CR0 ;;
full_loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR7 1 ; BLT.S LR7 {{ cr.full_limit }} full_loop ;;
{% endif %}
{% if groups > 1 %}
    BLT.S LR8 {{ cr.group_limit }} nonfinal ;;
{{ row(cr.tail_ds ~ '.L', false) }}
    HALT ;;
nonfinal:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail_ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR8 1 ; B group ;;
{% else %}
{{ row(cr.tail_ds ~ '.L', false) }}
{% endif %}
{% endif %}
    HALT ;;
