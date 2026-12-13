    SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR7 CR0 ; SET LR1 CR0 ;;
channel:
    SET LR9 CR0 ; SET LR3 LR2 ;;
height:
    SET LR8 CR0 ;;
chunk:
    SET LR12 LR3 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    DEC LR14 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% set chunks = (in0_d3 + 127) // 128 %}
{% if in0_d3 <= 32 %}
{% for i in range(in0_d3) %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.gather }}.H ; ADD LR12 LR12 {{ cr.step }} ; INC LR14 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% endfor %}
{% else %}
    {% if in0_d3 % 128 and chunks > 1 %}
    BEQ LR8 {{ lr.last_chunk }} width_tail ;;
    {% endif %}
width_full:
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.gather }}.H ; ADD LR12 LR12 {{ cr.step }} ; INC LR14 1 ; INC LR6 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR6 {{ cr.widths }}.L width_full ;;
    B gathered ;;
    {% if in0_d3 % 128 and chunks > 1 %}
width_tail:
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.gather }}.H ; ADD LR12 LR12 {{ cr.step }} ; INC LR14 1 ; INC LR6 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR6 {{ cr.widths }}.H width_tail ;;
    {% endif %}
{% endif %}
gathered:
    LD.MULT R0 LR4 {{ cr.operand }} ;;
{% if in0_d3 > 128 and in0_d3 % 128 %}
    BEQ LR8 {{ lr.last_chunk }} store_tail ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    B stored ;;
store_tail:
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store_batch }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
stored:
    SET LR3 LR12 ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.counts }}.L chunk ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.counts }}.H height ;;
    INC LR7 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.lanes }} no_wrap ;;
    SET LR1 CR0 ; INC LR2 1 ;;
no_wrap:
    BLT.S LR7 {{ cr.sizes }}.L channel ;;
    ADD LR2 LR2 {{ lr.batch_step }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.sizes }}.H batch ;;
    HALT ;;
