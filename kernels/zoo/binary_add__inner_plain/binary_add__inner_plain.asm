{# Add the two whole-layout rows directly, using each input's own format. #}
{% macro add(mask, prefetch=false, branch='', count=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} {% if count %}; DEC LR5 1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 %}
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add(cr.full, true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' loop') }}
{% endif %}
    {{ add(cr.full) }}
{% else %}
{% if out0_d2 // 128 <= 32 %}
{% if out0_d0 * out0_d1 > 1 %}
    SET LR5 {{ cr.rows }} ;;
    DEC LR5 1 ;;
row:
{% for i in range(out0_d2 // 128) %}
    {{ add(cr.full, true) }}
{% endfor %}
    {{ add(cr.tail, true, 'BLT.S CR0 LR5 row', true) }}
{% endif %}
{% for i in range(out0_d2 // 128) %}
    {{ add(cr.full, true) }}
{% endfor %}
    {{ add(cr.tail) }}
{% else %}
    SET LR5 {{ cr.rows }} ;;
    DEC LR5 1 ;;
row:
    SET LR3 {{ cr.blocks }} ;;
    DEC LR3 1 ;;
chunk:
    {{ add(cr.full, true) }}
    DEC LR3 1 ; BLT.S CR0 LR3 chunk ;;
    BEQ LR5 CR0 last ;;
    {{ add(cr.tail, true) }}
    DEC LR5 1 ; B row ;;
last:
    {{ add(cr.tail) }}
{% endif %}
{% endif %}
    HALT ;;
