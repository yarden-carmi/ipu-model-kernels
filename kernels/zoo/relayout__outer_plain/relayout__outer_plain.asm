{# Both neighbours use the same layout. Mask each channel's last row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
channel:
{% if in0_d1 > 128 %}
{% if (in0_d1 - 1) // 128 <= 32 %}
{% for i in range((in0_d1 - 1) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.fullcount}} rows ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.channels}} channel ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    HALT ;;
