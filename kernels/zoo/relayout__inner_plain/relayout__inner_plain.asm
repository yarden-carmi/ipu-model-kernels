{% macro gather(label, limit, mask) %}
    SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
{{ label }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR1 LR1 {{ cr.stride }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 {{ limit }} {{ label }} ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ; DEC LR4 1 ;;
n_loop:
    SET LR10 LR8 ; SET LR14 CR0 ;;
c_loop:
    SET LR11 LR10 ; SET LR15 CR0 ; SET LR5 CR0 ;;
w_loop:
    SET LR1 LR11 ; SET LR6 CR0 ;;
{% if in0_d2 // 128 %}
{% if in0_d2 // 128 <= 32 %}
{% for i in range(in0_d2 // 128) %}
    {{ gather('full_gather_' ~ i, 'LR7', cr.full_ds ~ '.L') }}
{% endfor %}
{% else %}
h_loop:
    {{ gather('full_gather', 'LR7', cr.full_ds ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.hlimit }} h_loop ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail_gather', cr.tail ~ '.H', cr.tail ~ '.L') }}
{% endif %}
    INC LR5 1 ; BLT.S LR5 LR7 no_carry ;;
    SET LR5 CR0 ; INC LR11 1 ;;
no_carry:
    INC LR15 1 ; BLT.S LR15 {{ cr.wlimit }} w_loop ;;
    ADD LR10 LR10 {{ cr.wchunks }} ; INC LR14 1 ; BLT.S LR14 {{ cr.climit }} c_loop ;;
    ADD LR8 LR8 {{ cr.nstride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.nlimit }} n_loop ;;
    HALT ;;
