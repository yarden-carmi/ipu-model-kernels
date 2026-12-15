{#- binary add with a row operand: in0 and out0 hold d2 (lanes) as ceil(d2/128) chunks of 128 lanes per (d0,d1) row;
    operand row c is chunk c of in1 at the same lanes. Loop: plane (d0*d1) x chunk; the last chunk stores only its
    valid lanes (its tail), so the padding lanes of out0 stay 0. -#}
{% macro row(mask, br) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.in1 }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1{% if br %} ; {{ br }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d2 > 128 %}
loop_a:
    {{ row(cr.full, 'BLT.S LR3 ' ~ cr.last_full ~ ' loop_a') }}
{% else %}
loop_a:
{% endif %}
    {{ row(cr.tail, '') }}
    SET LR3 CR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_plane }} loop_a ;;
    HALT ;;
