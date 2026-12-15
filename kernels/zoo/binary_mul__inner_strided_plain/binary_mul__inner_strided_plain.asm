{# Gather each pixel's affine result into its output lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ; SET LR9 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
channel:
    LD.MULT.CYCLIC LR3 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.c1 }} LR2 ; SET LR5 LR3 ;;
    {% for b in range(in0_d0) %}
    {% for chunk in range((in0_d1 + 127) // 128) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
    {% set start = (b * in0_d1 + chunk * 128) * ((in0_d2 + 127) // 128) %}
    SET LR7 CR0 ;;
    {% for i in range(start // 128) %}INC LR7 128 ;;
    {% endfor %}
    ADD LR7 LR7 LR4 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
pixel_{{b}}_{{chunk}}:
    MULT.RC.VE LR0 LR5 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ;;
    MULT.RC.VE LR1 LR5 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    MULT.RC.VE LR2 CR1 0 LR9 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR7 LR7 {{ cr.blocks }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR6 {{ cr.limit }} pixel_{{b}}_{{chunk}} ;;
    MULT.RC.VE LR0 LR5 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ;;
    MULT.RC.VE LR1 LR5 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    MULT.RC.VE LR2 CR1 0 LR9 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
    {% endfor %}
    {% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.channel_limit }} channel ;;
    HALT ;;
