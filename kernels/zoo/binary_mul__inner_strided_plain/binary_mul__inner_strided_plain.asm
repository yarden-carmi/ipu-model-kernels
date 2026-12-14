{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set heads = out0_d1 %}

{# One source row holds two interleaved heads. Extract both with one stride. #}
{% macro pair(second, next_source=false, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on_inv off LR0 ; ACTIVATE.QUANTIZE identity {{ cr.pair if second else cr.tail }}.L {{ qi }} {{ cr.gathered }} LR0 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in2 }} LR4 ; INC LR3 1 ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ tail }} {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.gathered }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if second %} ; INC LR5 2 ; LD.MULT.CYCLIC LR5 {{ cr.in2 }} LR4{% endif %} ;;
{% if second %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ tail }} {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ tail }} {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if next_source %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %}{% if branch %} ; BLT.S LR3 LR15 pairs{% endif %} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    INC LR1 32 ; INC LR4 128 ; DEC LR5 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if heads // 2 > 32 %}
pairs:
    {{ pair(true, true, true) }}
    {{ pair(true, heads % 2 != 0) }}
{% else %}
{% for i in range(heads // 2) %}
    {{ pair(true, 2*i+2 < heads) }}
{% endfor %}
{% endif %}
{% if heads % 2 %}
    {{ pair(false) }}
{% endif %}
    HALT ;;
