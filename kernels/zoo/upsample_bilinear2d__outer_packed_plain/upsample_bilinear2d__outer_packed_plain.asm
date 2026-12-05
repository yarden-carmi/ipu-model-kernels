{% set pack = 128 // in0_d1 %}
{% set rowstep = (in0_d3 + pack - 1) // pack %}
{% macro pixel(x) %}
{% set a = x // 2 %}
{% set b = [0, [in0_d3 - 1, a + 2 * (x % 2) - 1] | min] | max %}
    SET LR8 LR2 ; SET LR9 LR2 ; SET LR10 LR3 ;;
    INC LR8 {{ (a % pack) * in0_d1 }} ; INC LR9 {{ (b % pack) * in0_d1 + 128 }} ; INC LR10 {{ a // pack }} ;;
    SET LR11 LR3 ;;
    INC LR11 {{ b // pack }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR8 {{ cr.k9 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; SET LR10 LR4 ; SET LR11 LR4 ;;
    MULT.EE LR9 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; INC LR10 {{ a // pack }} ; INC LR11 {{ b // pack }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR8 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR9 {{ cr.k1 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
yloop:
    SET LR4 LR3 ;;
    BNE LR6 CR0 yplus ;;
    BEQ LR3 CR0 yready ;;
    DEC LR4 {{ rowstep }} ; B yready ;;
yplus:
    BEQ LR3 {{ cr.ylim }} yready ;;
    INC LR4 {{ rowstep }} ;;
yready:
{% for x in range(ow) %}
    {{ pixel(x) }}
{% endfor %}
    SET LR14 CR0 ;; INC LR14 128 ;;
    BNE LR7 LR14 nostore ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR7 CR0 ;;
nostore:
    INC LR5 1 ; INC LR6 1 ;;
    BNE LR6 CR1 advance ;; B ynext ;;
advance:
    SET LR6 CR0 ; INC LR3 {{ rowstep }} ;;
ynext:
    BLT.S LR5 {{ cr.outrows }} yloop ;;
    INC LR2 1 ;; BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
