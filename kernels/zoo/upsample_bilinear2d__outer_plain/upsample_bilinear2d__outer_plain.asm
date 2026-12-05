{% set w9 = cr.f9 if format == 'fp32' else cr.k9 %}
{% set w3 = cr.f3 if format == 'fp32' else cr.k3 %}
{% set w1 = cr.f1 if format == 'fp32' else cr.k1 %}
{% macro tap(reg, weight, first) %}
    MULT.EE {{ reg }} {{ weight }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR1 {{ cr.one }}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
channel:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR1 CR0 ;;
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
    SET LR15 LR2 ;; INC LR15 128 ;;
{% for y in range(oh) %}
{% set a = y // 2 %}
{% set b = [0, [in0_d2 - 1, a + 2 * (y % 2) - 1] | min] | max %}
    SET LR13 LR10 ; SET LR14 LR12 ; SET LR4 LR10 ;;
    INC LR13 {{ a * in0_d3 }} ; INC LR14 {{ a * in0_d3 }} ; SET LR5 LR12 ;;
    LD.MULT R0 LR13 {{ cr.in0 }} ; INC LR4 {{ b * in0_d3 }} ;;
    LD.MULT R1 LR14 {{ cr.in0 }} ; INC LR5 {{ b * in0_d3 }} ;;
    MULT.EE LR2 {{ w9 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR15 {{ w3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.one }}.L ; LD.MULT R1 LR5 {{ cr.in0 }} ;;
    {{ tap('LR2', w3, false) }}
    MULT.EE LR15 {{ w1 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.one }}.L ;;
    INC LR1 1 ;;
{% endfor %}
    SET LR13 CR0 ;; INC LR13 128 ;;
    BNE LR1 LR13 notfull ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR1 CR0 ;;
notfull:
    INC LR9 1 ; INC LR11 1 ;;
    BNE LR11 CR1 xadv ;; B xnext ;;
xadv:
    SET LR11 CR0 ; INC LR10 1 ;;
xnext:
    SET LR13 CR0 ;; INC LR13 {{ ow }} ;;
    BLT.S LR9 LR13 xloop ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
