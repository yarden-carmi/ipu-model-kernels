{% macro tap(index, weight, first) %}
    MULT.EE {{ index }} {{ weight }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR1 {{ cr.one }}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
channel:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR1 CR0 ; SET LR7 CR0 ;;
yloop:
    SET LR8 LR5 ;;
    BNE LR6 CR0 ypos ;;
    BEQ LR5 CR0 yready ;;
    DEC LR8 {{ in0_d3 }} ; B yready ;;
ypos:
    INC LR8 {{ in0_d3 }} ;;
    SET LR13 CR0 ;; INC LR13 {{ in0_d2 * in0_d3 }} ;;
    BLT.S LR8 LR13 yready ;;
    DEC LR8 {{ in0_d3 }} ;;
yready:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
xloop:
    SET LR12 LR10 ;;
    BNE LR11 CR0 xpos ;;
    BEQ LR10 CR0 xready ;;
    DEC LR12 1 ; B xready ;;
xpos:
    INC LR12 1 ;;
    SET LR13 CR0 ;; INC LR13 {{ in0_d3 }} ;;
    BLT.S LR12 LR13 xready ;;
    DEC LR12 1 ;;
xready:
    ADD LR13 LR5 LR10 ; ADD LR14 LR5 LR12 ; ADD LR15 LR8 LR10 ;;
    {{ tap('LR13', cr.weight9, true) }}
    {{ tap('LR14', cr.weight3, false) }}
    {{ tap('LR15', cr.weight3, false) }}
    ADD LR15 LR8 LR12 ;;
    {{ tap('LR15', cr.weight1, false) }}
    INC LR1 1 ; INC LR9 1 ; INC LR11 1 ;;
    BNE LR11 CR1 xadv ;; B xnext ;;
xadv:
    SET LR11 CR0 ; INC LR10 1 ;;
xnext:
    SET LR13 CR0 ;; INC LR13 128 ;;
    BNE LR1 LR13 notfull ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR1 CR0 ;;
notfull:
    SET LR13 CR0 ;; INC LR13 {{ ow }} ;;
    BLT.S LR9 LR13 xloop ;;
    INC LR4 1 ; INC LR6 1 ; INC LR7 1 ;;
    BNE LR6 CR1 yadv ;; B ynext ;;
yadv:
    SET LR6 CR0 ; INC LR5 {{ in0_d3 }} ;;
ynext:
    SET LR13 CR0 ;; INC LR13 9 ;;
    BNE LR7 LR13 groupnext ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_end }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR1 CR0 ; SET LR7 CR0 ;;
groupnext:
    SET LR13 CR0 ;; INC LR13 {{ oh }} ;;
    BLT.S LR4 LR13 yloop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
