{# out0[h,d] = in2[h,d] - in0[1 + 64h + 2d] * in1[d]
   stage 1: out0 row h <- in0 gathered (offset 1, stride 2) * in1 (the stored product, e2)
   stage 2: out0 row h <- in2 row h - out0 row h #}
{% set stride = 2 %}
{% macro head_mul(head) %}
{% set start = 1 + head * out0_d3 * stride %}
    SET LR12 CR0 ;;
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if start // 128 %}INC LR0 {{ start // 128 }} ; {% endif %}{% if start % 128 %}ADDBI LRD6 {{ start % 128 }} ; {% endif %};;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; SET LR3 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR3 {{ out0_d3 }} ;;
h_{{ head }}:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; DEC LR3 1 ;;
    INC LR4 1 ; ADDBI LRD6 {{ stride }} ; ADDBI LRD8 1 ; BGT.S LR3 CR0 h_{{ head }} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    DEC LR1 1 ;;
{% for head in range(out0_d1) %}
{{ head_mul(head) }}
    ACTIVATE.QUANTIZE identity {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
    SET LR1 CR0 ; SET LR0 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
{% for head in range(out0_d1) %}
    MULT.VE LR0 CR1 0 LR13 {{ cr.pack_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR13 {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in2 }}{% endif %} ;;
{% endfor %}
    HALT ;;
