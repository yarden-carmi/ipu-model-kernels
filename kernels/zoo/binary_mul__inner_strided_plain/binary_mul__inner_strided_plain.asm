{# Each producer row holds two heads; scatter only the odd lanes. #}
{% macro compute(slot, prefetch=false) %}
{% for lane in range(out0_d3) %}
    MULT.RC.VE {{ slot }} LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 {% if not loop.first %}; INC LR5 1 ; ADDBI LRD8 2 ; ADDBI LRD10 1{% endif %}{% if loop.last %}; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.product }} LR0{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.product }} ; SET LR5 CR0 ; SET LR9 {{ cr.odd }} ; SET LR11 CR0 ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.in2 }} ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; DEC LR6 1 ; SET LR9 {{ cr.odd }} ;;
    SET LR5 CR0 ; SET LR11 CR0 ;;
token:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR3 CR0 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% if out0_d1 <= 14 %}
{% for h in range(out0_d1) %}
    {{ compute('LR13' if h % 2 else 'LR0', h % 2 and not loop.last) }}
{% endfor %}
{% else %}
head:
    {{ compute('LR4') }}
    INC LR3 1 ;;
    BEQ LR3 {{ cr.heads }} next_token ;;
    BNE LR4 CR0 next_source ; SET LR4 LR13 ;;
    B head ;;
next_source:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR4 CR0 ; B head ;;
{% endif %}
next_token:
{% if out0_d0 * out0_d2 > 1 %}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.tokens }} token ;;
{% endif %}
    HALT ;;
