{% set ip = [1, 128 // in0_d3] | max %}
{% set op = [8, ip] | min %}
{% macro segment(src, dst, n) %}
    SET LR4 LR9 ; SET LR5 LR10 ; SET LR6 LR9 ;;
    SET LR7 LR10 ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-n }} ; ADDBI LRD4 {{ src + n - 8 }} ; ADDBI LRD6 {{ dst + n - 8 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% for g in range((in0_d2 + op - 1) // op) %}
{% set start = g * op %}
{% set count = [op, in0_d2-start] | min %}
{% set source = start // ip %}
    SET LR3 LR0 ;;
{% if source %}    INC LR3 {{ source }} ;;
{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ;;
{% if start % ip == 0 and count * in0_d3 <= 128 %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
{% for r in range(count) %}
{% if (start+r) // ip != source and (start+r) % ip == 0 %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ;;
{% endif %}
{% for i in range(0, in0_d3, 8) %}
{% set n = [8, in0_d3-i] | min %}
{{ segment(((start+r) % ip)*in0_d3+i, r*in0_d3+i, n) }}
{% endfor %}
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastds if loop.last else cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    INC LR0 {{ (in0_d2 + ip - 1) // ip }} ; INC LR12 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 nowrap ;;
    INC LR1 1 ;;
nowrap:
    BLT.S LR12 {{ cr.channels }} channel ;;
    HALT ;;
