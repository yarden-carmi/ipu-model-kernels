{#- in0 is stored with its flat index f = t + d1*d (the view is transposed), so each output lane gathers one
    element per word: row f // 128, lane f % 128, summed by AGG.SUM into lane d % 128 of R_ACC. Per output row
    (b, t, c) the lanes walk f += d1: lane step SM = d1 % 128, row step SJ = d1 // 128 plus a carry. -#}
{% set W = out0_d2 // 128 %}
{% set D1 = in0_d1 %}
{% set SJ = in0_d1 // 128 %}
{% set SM = in0_d1 % 128 %}
{% set PADR = (((out0_d1 + 255) // 256) * 256 - out0_d1) * W %}
{#- reg += n, one word per 128 (an immediate holds at most 128 here) -#}
{% macro bigint(reg, n) %}{% for k in range(n // 4096) %}{% for j in range(32) %}    INC {{ reg }} 128 ;;
{% endfor %}{% endfor %}{% for k in range((n // 128) % 32) %}    INC {{ reg }} 128 ;;
{% endfor %}{% if n % 128 %}    INC {{ reg }} {{ n % 128 }} ;;
{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; INC LR15 128 ;;
batch_top:
    SET LR12 LR14 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
t_loop:
{% for c in range(W) %}
    ADD LR1 LR14 LR8 ; SET LR2 LR9 ; SET LR3 CR0 ;;
{% if c > 0 %}
{{ bigint('LR1', c * D1) }}
    SET LR4 CR0 ; MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    SET LR4 CR0 ; MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
elem_{{ c }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ;;
    SET LR6 LR2 ; INC LR3 1 ; INC LR4 1 ;;
{% if SM > 0 %}
    INC LR6 {{ SM }} ;;
{% endif %}
    BLT.S LR6 LR15 nowrap_{{ c }} ; {% if SJ > 0 %}INC LR1 {{ SJ }} ; {% endif %}SET LR2 LR6 ;;
    SUB LR2 LR6 LR15 ; INC LR1 1 ;;
nowrap_{{ c }}:
    BLT.S LR4 LR15 elem_{{ c }} ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR12 1 ;;
    INC LR5 1 ;;
{% endfor %}
    SET LR6 LR9 ;;
    INC LR6 1 ;;
    BLT.S LR6 LR15 tnowrap ; SET LR9 LR6 ;;
    SET LR9 CR0 ; INC LR8 1 ;;
tnowrap:
    INC LR10 1 ; BLT.S LR10 {{ cr.token_limit }} t_loop ;;
{% if PADR > 0 %}
    SET LR3 CR0 ;;
zero:
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR6 LR5 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; BLT.S LR3 {{ cr.zero_limit }} zero ;;
{% endif %}
{{ bigint('LR14', D1 * W) }}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.batch_limit }} batch_top ;;
    HALT ;;
