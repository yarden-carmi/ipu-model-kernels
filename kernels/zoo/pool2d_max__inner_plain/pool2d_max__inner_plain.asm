{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR7 CR0 ;;
batch:
    SET LR11 CR0 ;;
row:
    SET LR3 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
pixel:
    ADD LR5 LR0 LR3 ; SET LR4 CR0 ; ADD LR8 LR9 CR1 ;;
    DEC LR4 1 ;;
channel:
    ADD LR6 LR5 {{ cr.row_step }} ; INC LR4 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ;;
    {% if in0_d3 > 128 and stride == 1 %}
    SET LR12 CR0 ;; INC LR12 128 ;; BNE LR8 LR12 normal_top ;;
    ADD LR12 LR5 CR1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; ADD LR12 LR6 CR1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
    B channel_done ;;
normal_top:
    {% endif %}
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.plane }} ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
    {% if in0_d3 > 128 and stride == 1 %}channel_done:{% endif %}
    {% if in0_d3 > 128 and stride == 1 %}
    ADD LR5 LR5 {{ cr.plane }} ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR9 {{ stride }} ; INC LR10 1 ;;
    {% if in0_d3 > 128 %}
    SET LR12 CR0 ;; INC LR12 128 ;; BLT.S LR9 LR12 no_wrap ;;
    DEC LR9 128 ; INC LR3 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR10 {{ cr.width }} pixel ;;
    ADD LR0 LR0 {{ cr.y_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.height }} row ;;
    ADD LR0 LR0 {{ cr.input_fix }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
