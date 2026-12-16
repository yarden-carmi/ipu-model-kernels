{# out0[h,e,d] : e=0 -> in3[h,d]; e=1 -> in2[h,d] + in0[576-strided: 1+64h+2d] * in1[d]; one row per (h,e) #}
{% set stride = 2 %}
{% macro head_op(head) %}
{% set start = head * out0_d3 * stride %}
    SET LR12 CR0 ;;
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if start // 128 %}INC LR0 {{ start // 128 }} ; {% endif %}ADDBI LRD6 {{ start % 128 + 1 }} ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; SET LR3 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR3 {{ out0_d3 }} ;;
h_{{ head }}:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; DEC LR3 1 ;;
    INC LR4 1 ; ADDBI LRD6 {{ stride }} ; ADDBI LRD8 1 ; BGT.S LR3 CR0 h_{{ head }} ;;
    SET LR13 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    {% if head > 0 %}INC LR13 {{ head }} ; {% endif %}INC LR1 {{ 2 * head + 1 }} ;;
    LD.MULT R0 LR13 {{ cr.in2 }} ;;
    MULT.VE LR5 CR1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR5 CR0 ;;
    LD.MULT R0 LR13 {{ cr.in3 }} ; SET LR1 CR0 ;;
    {% if head > 0 %}INC LR1 {{ 2 * head }} ;;{% endif %}
    MULT.VE LR5 CR1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% for head in range(out0_d1) %}
{{ head_op(head) }}
{% endfor %}
    HALT ;;
