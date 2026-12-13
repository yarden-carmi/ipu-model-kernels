{% set chunks = (k + 127) // 128 %}
{# Keep the vector path's four resident K rows and stream one weight ahead. #}
{% set slots = [0, 1, 5, 6] %}
{% macro dot(count, next_weight=true, branch='') %}
{% for j in range(count) %}
 MULT.RC.VV LR{{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L{% if j == 0 %} ; INC LR4 1{% endif %}{% if not loop.last or next_weight %} ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 {{ 1 + (chunks - count if loop.last else 0) }}{% endif %}{% if loop.last %}{{ branch }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro group(count, label, ds) %}
{% for j in range(count) %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR{{ slots[j] }} ; INC LR2 1 ;;
{% endfor %}
 SET LR4 LR15 ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
{% if ds > 1 %}
 SET LR14 CR0 ;;
{% set end = ds - 2 - (1 if count == 1 else 0) %}
{% if end < 0 %}
 DEC LR14 {{ -end }} ;;
{% elif end %}
 INC LR14 {{ end }} ;;
{% endif %}
{{ label }}:
 {{ dot(count, true, ' ; BLT.S LR4 LR14 ' ~ label) }}
{% endif %}
 {{ dot(count, false) }}
{% endmacro %}
{% macro tile(label, ds) %}
 LD.MULT R0 LR10 {{ cr.b }} ; INC LR10 1 ; SET LR2 LR13 ;;
 SET LR11 LR3 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if chunks <= 32 %}
{% for g in range((chunks + 3) // 4) %}
 {{ group([4, chunks - g * 4] | min, label ~ '_' ~ g, ds) }}
{% if not loop.last %}
 INC LR11 4 ;;
 SET LR3 LR11 ;;
{% endif %}
{% endfor %}
{% else %}
 SET LR8 {{ cr.groups }} ;;
{{ label }}_groups:
 {{ group(4, label ~ '_dot', ds) }}
 INC LR11 4 ;;
 SET LR3 LR11 ; DEC LR8 1 ; BNE LR8 CR1 {{ label }}_groups ;;
{% if chunks % 4 %}
 {{ group(chunks % 4, label ~ '_last', ds) }}
{% endif %}
{# The last full group already restored LR3, so advance to the next tile. #}
{% if chunks % 4 == 0 %}
 ADD LR3 LR3 {{ cr.tile_step }} ;;
{% endif %}
{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full if ds == 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 INC LR1 128 ; SET LR15 CR0 ;;
 ADD LR5 LR1 LR1 ;;
 ADD LR6 LR5 LR1 ; SET LR7 CR0 ; SET LR12 {{ cr.rows }} ;;
 DEC LR15 1 ; DEC LR7 1 ; DEC LR13 1 ;;
matrix_row:
 SET LR10 LR15 ; SET LR3 LR15 ; SET LR9 {{ cr.blocks }} ;;
{% if n >= 128 %}
{% if n % 128 %}
 DEC LR9 1 ;;
{% endif %}
vector_full:
 {{ tile('vector_body', 128) }}
 DEC LR9 1 ; BNE LR9 CR1 vector_full ;;
{% endif %}
{% if n % 128 %}
 {{ tile('vector_tail', n % 128) }}
{% endif %}
 ADD LR13 LR13 {{ cr.width }} ; DEC LR12 1 ; BNE LR12 CR1 matrix_row ;;
 HALT ;;
