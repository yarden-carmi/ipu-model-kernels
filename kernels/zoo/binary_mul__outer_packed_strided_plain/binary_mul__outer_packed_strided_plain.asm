    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 1 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR12 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; SET LR13 CR0 ;;
{% if (in0_d1 + 127) // 128 > 1 %}    INC LR13 {{(in0_d1 + 127) // 128 - 1}} ;;{% endif %}
chunk:
    SET LR4 CR0 ;;
pixel:
{% for group in range((in0_d2 + 63) // 64) %}
    SET LR6 LR12 ; SET LR7 CR0 ; SET LR5 CR0 ;;
{% for g in range(group) %}
    INC LR6 {{64 * ((in0_d1 + 127) // 128) - 1}} ; INC LR7 64 ;;
    INC LR6 1 ;;
{% endfor %}
    DEC LR5 1 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ [64, in0_d2 - group * 64] | min - 1 }} ;;
    LD.MULT.CYCLIC LR7 {{cr.c0}} LR0 ;;
    LD.MULT R0 LR6 {{cr.in0}} ;;
channel_{{group}}:
    MULT.RC.VE LR0 LR4 0 LR3 {{cr.active}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.active}}.L ; INC LR5 1 ; ADD LR6 LR6 {{cr.batch_step}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.RC.VE LR1 CR1 0 LR3 {{cr.active}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.active}}.L ;;
    MULT.RC.VE LR0 LR4 0 LR3 {{cr.active}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.active}}.L ; INC LR5 1 ; SUB LR6 LR6 {{cr.next_step}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.RC.VE LR1 CR1 0 LR3 {{cr.active}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.active}}.L ; INC LR7 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR7 {{cr.c0}} LR0 ; BLT.S LR9 LR10 channel_{{group}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if loop.last else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
{% endfor %}
    INC LR4 1 ; BLT.S LR4 LR11 pixel ;;
    INC LR12 1 ; BLT.S LR12 LR13 chunk ;;
    HALT ;;
