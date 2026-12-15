{% set pack = [in0_d2, 4 + 3 * (7 // in0_d2)] | min %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set chunks = (pack * in0_d3 + 127) // 128 %}
{% set last = (((in0_d2 - 1) % pack + 1) * in0_d3 + 127) // 128 %}
{% macro product(ds, first=false) -%}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}.L
{%- endmacro %}
{% macro group(tag, count, bound, ds, first=false, final=false, repeat=false) %}
 {% if count <= 32 %}
 {% for i in range(count - 1) %}
 {{ product(cr.valid, first and i == 0) }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% endfor %}
 {% else %}
 SET LR5 CR0 ;;
 {{ product(cr.valid, first) }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{{ tag }}_chunk:
 {{ product(cr.valid) }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ bound }} {{ tag }}_chunk ;;
 {% endif %}
 {% if final %}
 {{ product(ds, first and count == 1) }} ; ADD LR2 LR2 {{ cr.skip }} ; SET LR7 LR6 ; INC LR6 2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BLT.S LR6 {{ cr.rowsm1 }} channel ;;
 {% else %}
 {{ product(ds, first and count == 1) }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% if repeat %} ; INC LR4 1 ; BLT.S LR4 {{ cr.groups_m3 }} middle{% endif %} ;;
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
 SET LR9 CR1 ;;
{% if groups == 1 and chunks == 1 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR4 {{ cr.rowsm1 }} ;;
 DEC LR4 2 ; BLT.S LR6 {{ cr.rowsm1 }} fast_channel ;;
 BEQ LR0 CR0 fast_last ;;
fast_channel:
 {{ product(cr.lastds, true) }} ; INC LR2 1 ; ADD LR7 LR6 CR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
 SET LR7 LR6 ; INC LR6 2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BLT.S LR6 LR4 fast_channel ;;
fast_last:
 {{ product(cr.lastds, true) }} ; ADD LR7 LR6 CR1 ; ACTIVATE.QUANTIZE identity {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% else %}
channel:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR7 LR6 CR1 ; ACTIVATE.QUANTIZE identity {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7{% if groups > 32 or chunks > 8 %} ; SET LR4 CR0{% endif %} ;;
{% if groups <= 32 and chunks <= 8 %}
{% for y in range(groups - 1) %}
 {{ group('row', chunks, cr.chunks_loop, cr.tail4, first=y == 0) }}
{% endfor %}
{% elif groups > 1 %}
 {{ group('first', chunks, cr.chunks_loop, cr.tail4, first=true) }}
 {% if groups > 2 %}
middle:
 {{ group('mid', chunks, cr.chunks_loop, cr.tail4, repeat=true) }}
 {% endif %}
{% endif %}
 {{ group('last', last, cr.last_loop, cr.lastds, first=groups == 1, final=true) }}
{% endif %}
 HALT ;;
