{% macro pixel(y) %}
{% set a = y // 2 %}
{% set b = [0, [in0_d2 - 1, a + 2 * (y % 2) - 1] | min] | max %}
    SET LR8 LR2 ; SET LR9 LR2 ; SET LR10 LR12 ;;
    INC LR9 128 ; INC LR10 {{ a * in0_d3 }} ; SET LR11 LR13 ;;
    INC LR11 {{ a * in0_d3 }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR8 {{ cr.k9 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; SET LR10 LR12 ; SET LR11 LR13 ;;
    MULT.EE LR9 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; INC LR10 {{ b * in0_d3 }} ; INC LR11 {{ b * in0_d3 }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR8 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR9 {{ cr.k1 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
channel:
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR7 CR0 ;;
xloop:
    SET LR13 LR12 ;;
    BNE LR14 CR0 xplus ;;
    BEQ LR12 CR0 xready ;;
    DEC LR13 1 ; B xready ;;
xplus:
    BEQ LR12 {{ cr.xlim }} xready ;;
    INC LR13 1 ;;
xready:
{% for y in range(oh) %}
    {{ pixel(y) }}
{% endfor %}
    SET LR10 CR0 ;; INC LR10 128 ;;
    BNE LR7 LR10 nostore ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR7 CR0 ;;
nostore:
    INC LR15 1 ; INC LR14 1 ;;
    BNE LR14 CR1 xadvance ;; B xnext ;;
xadvance:
    SET LR14 CR0 ; INC LR12 1 ;;
xnext:
    BLT.S LR15 {{ cr.owlimit }} xloop ;;
    INC LR2 1 ;; BLT.S LR2 {{ cr.totalchannels }} channel ;;
    HALT ;;
