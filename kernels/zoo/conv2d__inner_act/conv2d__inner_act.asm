{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.structures ~ '.L' %}
{% set blocks = (cout + 127) // 128 %}
{% macro offset(reg, n) %}
{% for a in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-a]|min }} ;;
{% endfor %}
{% endmacro %}
{# Consume the current weight vector while fetching the next one. #}
{% macro mac(scalar, branch='', first=false) %}
{% for part in range(3) %}
 MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if first and loop.first else 'ACC.ADD' }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {{ branch if loop.last else '' }} ;;
{% endfor %}
{% endmacro %}
{% macro gather(b, load=false) %}
 MULT.EE LR10 CR1 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM.FIRST LR12 {{ cr.width }}.H ; INC LR12 1 {% if load %}; INC LR3 {{ stride }} ; LD.MULT R0 LR3 {{ cr.pixels }} {% endif %} ;;
 MULT.EE LR11 CR1 0 LR0 {{ ds }} {{ cr.x_config }}.H ; AGG.SUM LR12 {{ cr.width }}.H ; LD.MULT R1 LR13 {{ cr.pixels }} ;;
 MULT.EE LR11 CR1 0 LR0 {{ ds }} {{ cr.x_config }}.H ; AGG.SUM LR12 {{ cr.width }}.H {% if load %}; INC LR13 {{ stride }} ; INC LR6 {{ stride }} ; LD.MULT R1 LR6 {{ cr.pixels }} ; BLT.S LR3 {{ cr.x_config }}.L transpose_x_{{ b }} {% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR14 CR0 ;;
row:
{% for b in range(blocks) %}
 SET LR3 CR0 ; SET LR14 LR1 ;;
 DEC LR14 1 ;;
 {% if b %}{{ offset('LR14', b) }}{% endif %}
col_{{ b }}:
 SET LR5 CR1 ;;
 {% if b %}ADD LR5 LR5 {{ cr.weight_block }} ;;{% endif %}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 {{ mac('CR1', first=true) }}
 {% for x in range(kw) %}
 {% set tag = b ~ '_' ~ x %}
 SET LR7 LR3 ; SET LR12 LR2 ; SET LR4 LR2 ;;
 {{ offset('LR7', x-padding) }}
 {{ offset('LR12', -padding) }}
 {{ offset('LR4', kh-padding-1) }}
 tap_{{ tag }}:
 BLT.S LR7 CR0 skip_{{ tag }} ;;
 BGE.S LR7 {{ cr.width }}.L skip_{{ tag }} ;;
 BLT.S LR12 CR0 skip_{{ tag }} ;;
 BGE.S LR12 {{ cr.height }}.L skip_{{ tag }} ;;
  SET LR13 LR12 ; SET LR9 LR7 ; SET LR15 CR0 ;;
  {% if in0_d3 > 128 %}ADD LR13 LR13 LR12 ;;{% endif %}
 INC LR15 128 ;;
 chunk_{{ tag }}:
 BLT.S LR9 LR15 address_{{ tag }} ;;
 DEC LR9 128 ; INC LR13 1 ; B chunk_{{ tag }} ;;
 address_{{ tag }}:
 ADD LR8 LR13 {{ cr.last_channel }} ; SUB LR6 LR13 {{ cr.input_tiles }} ;;
 channel_{{ tag }}:
 LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.input_tiles }} ;;
 {{ mac('LR9', '; BLT.S LR6 LR8 channel_' ~ tag) }}
 B next_{{ tag }} ;;
 skip_{{ tag }}:
 ADD LR5 LR5 {{ cr.height }}.H ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 next_{{ tag }}:
 INC LR12 1 ; BLT.S LR12 LR4 tap_{{ tag }} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 {{ blocks }} ; INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.x_config }}.L col_{{ b }} ;;
{% endfor %}
 {{ offset('LR1', out0_d3 * blocks) }}
 INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.end_y }}.L advance_row ;;
 HALT ;;
advance_row:
 SET LR15 CR0 ; SET LR8 CR0 ;;
 INC.MODP2 LR15 LR2 2 ; INC LR8 {{ stride }} ;;
 BGE.S LR15 LR8 row ;;
 ADD LR14 LR14 {{ cr.end_y }}.H ; B row ;;
