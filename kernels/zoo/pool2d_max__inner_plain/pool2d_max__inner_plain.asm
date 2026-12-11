{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{# Gather each 2x2 window from the two source rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR7 CR0 ; SET LR14 CR0 ;;
channel:
    SET LR11 CR0 ; SET LR2 LR1 ;;
row:
    SET LR5 LR0 ; ADD LR6 LR0 {{ cr.row_step }} ; SET LR9 CR0 ;;
    SET LR8 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    INC LR8 1 ;;
    {% if in0_d3 <= 128 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
pixel_fast:
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR10 1 ;;
    INC LR4 1 ; INC LR9 {{ stride }} ; INC LR8 {{ stride }} ;;
    SET LR12 CR0 ;; INC LR12 {{ out0_d3 }} ;; BLT.S LR10 LR12 pixel_fast ;;
    {% else %}
pixel:
    {% if in0_d3 > 128 and stride == 1 %}
    SET LR12 CR0 ;; INC LR12 128 ;; BEQ LR8 LR12 boundary ;;
    {% endif %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; INC LR10 1 ;;
    {% if in0_d3 > 128 and stride == 1 %}B pixel_done ;;
boundary:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; ADD LR12 LR5 CR1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; ADD LR12 LR6 CR1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; INC LR10 1 ;;
pixel_done:
    {% endif %}
    INC LR4 1 ; INC LR9 {{ stride }} ; INC LR8 {{ stride }} ;;
    {% if in0_d3 > 128 %}
    SET LR12 CR0 ;; INC LR12 128 ;; BLT.S LR9 LR12 no_wrap ;;
    DEC LR9 128 ; DEC LR8 128 ; INC LR5 1 ;;
    INC LR6 1 ;;
no_wrap:
    {% endif %}
    {% if out0_d3 > 128 %}
    SET LR12 CR0 ;; INC LR12 128 ;; BNE LR4 LR12 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ qo }} {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR4 CR0 ;;
not_full:
    {% endif %}
    SET LR12 CR0 ;; INC LR12 {{ out0_d3 }} ;; BLT.S LR10 LR12 pixel ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR2 ;;
    ADD LR2 LR2 {{ cr.out_step }} ; ADD LR0 LR0 {{ cr.y_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.height }} row ;;
    ADD LR0 LR0 {{ cr.input_fix }} ; INC LR1 {{ (out0_d3 + 127) // 128 }} ; INC LR14 1 ;;
    {% if in0_d0 > 1 %}
    SET LR12 CR0 ;; INC LR12 {{ in0_d1 }} ;; BNE LR14 LR12 same_batch ;;
    ADD LR1 LR1 {{ cr.batch_output_fix }} ; SET LR14 CR0 ;;
same_batch:
    {% endif %}
    INC LR13 1 ; BLT.S LR13 {{ cr.total_channels }} channel ;;
    HALT ;;
