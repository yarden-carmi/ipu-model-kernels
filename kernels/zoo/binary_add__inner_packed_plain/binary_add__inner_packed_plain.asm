{% set n = (out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3) %}
{% macro fast(mask, branch=false, final=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if final %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% if branch %} ; BLT.S LR5 {{ cr.fast_limit }} fast_row{% endif %}{% endif %} ;;
{% endmacro %}
{% if n <= 32 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 > 1 %}
fast_row:
{% for i in range(n) %}
    {{ fast(cr.tail if i == n - 1 else cr.full, i == n - 1) }}
{% endfor %}
{% endif %}
{% for i in range(n) %}
    {{ fast(cr.tail if i == n - 1 else cr.full, false, i == n - 1) }}
{% endfor %}
{% else %}
{% macro row(mask, final=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR7 {{ cr.width }} ;;
row:
    DEC LR7 1 ;;
    BEQ LR7 CR0 last ;;
    {{ row(cr.full) }}
    LD.MULT R0 LR5 {{ cr.in0 }} ; B row ;;
last:
    {{ row(cr.tail) }}
    SET LR7 {{ cr.width }} ; BLT.S LR6 {{ cr.limit }} next ;;
    HALT ;;
next:
    LD.MULT R0 LR5 {{ cr.in0 }} ; B row ;;
{% endif %}
