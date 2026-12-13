    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
column:
    SET LR4 CR0 ; SET LR5 LR2 ;;
channel:
    ADD LR6 LR5 LR12 ; SET LR7 LR11 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ;;
{% set packing = [1, 128 // in0_d3] | max %}
{% if in0_d3 <= 128 and in0_d2 <= 128 and in0_d2 % packing == 0 and packing <= 32 and in0_d2 // packing <= 32 %}
    DEC LR9 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% for group in range(in0_d2 // packing) %}
    SET LR7 LR11 ;;
{% for i in range(packing) %}
    MULT.EE LR7 CR1 0 LR0 {{ cr.masks }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.masks }}.L ; INC LR9 1 {% if i > 0 %}; ADD LR7 LR7 {{ cr.in0_d3 }}{% endif %}{% if loop.last and group + 1 < in0_d2 // packing %}; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% endfor %}
    B last_chunk ;;
{% else %}
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.masks }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.masks }}.L ; INC LR8 1 ; INC LR10 1 ;;
    INC LR9 1 ; BLT.S LR10 {{ cr.pack }} no_group ;;
    SET LR10 CR0 ; SET LR7 LR11 ; ADD LR6 LR6 {{ cr.step }} ;;
    B group_done ;;
no_group:
    ADD LR7 LR7 {{ cr.in0_d3 }} ;;
group_done:
    BEQ LR8 {{ cr.in0_d2 }} last_chunk ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR9 LR14 gather ;;
    LD.MULT R1 LR1 {{ cr.operand }} ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    MULT.VE LR14 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR9 CR0 ;;
    INC LR1 1 ;;
    B gather ;;
{% endif %}
last_chunk:
    LD.MULT R1 LR1 {{ cr.operand }} ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    MULT.VE LR14 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR5 LR5 {{ cr.stride }} ; INC LR4 1 ;;
    INC LR1 1 ;;
    BLT.S LR4 {{ cr.in0_d1 }} channel ;;
    INC LR3 1 ; INC LR11 1 ; SET LR14 CR0 ;;
    BEQ LR3 {{ cr.in0_d3 }} next_batch ;;
    INC LR14 128 ;;
    BLT.S LR11 LR14 column ;;
    SET LR11 CR0 ; INC LR12 1 ;;
    B column ;;
next_batch:
    SET LR2 LR5 ; BLT.S LR1 {{ cr.rows }} batch ;;
    HALT ;;
