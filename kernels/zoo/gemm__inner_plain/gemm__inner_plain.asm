{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set c = (in0_d2 + 127) // 128 %}
{% set mpos = in0_d1 %}
{% set r = mpos % 128 %}
{% set head = [mpos, 128 - r] | min if r else 0 %}
{% set slots = ['LR0', 'LR1', 'LR8', 'LR15'] %}
{# Each segment fills consecutive lanes of one packed output row. A pair
   can share a row across its feature boundary without spilling R_ACC. #}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% macro initialize() %}
 {% if bias %}LD.MULT R1 LR10 {{ cr.b }} ; INC LR10 1 ;;
 MULT.VE LR1 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
 {% else %}MULT.EE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
 {% endif %}
{% endmacro %}
{% macro dot(label, drain) %}
{% for j in range(c) %}
 MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR2 {{ f }}{% if j == 0 %} ; INC LR2 1{% endif %}{% if j < c - 1 or not drain %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %}{% if j == c - 1 and not drain %} ; BLT.S LR2 LR14 {{ label }}_position{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro segment(label, start, count) %}
{% if not start %}{{ initialize() }}{% endif %}
 SET LR2 {{ cr.minusone }} ; SET LR14 {{ cr.minusone }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% if start %}INC LR2 {{ start }} ;;{% endif %}
{% if c <= 4 %}
{% if count > 1 %}
 INC LR14 {{ start + count - 1 - (1 if c == 1 else 0) }} ;;
{{ label }}_position:
 {{ dot(label, false) }}
{% endif %}
 {{ dot(label, true) }}
{% else %}
 INC LR14 {{ start + count }} ;;
{{ label }}_position:
 SET LR8 LR4 ; SET LR15 {{ cr.width }} ; INC LR2 1 ;;
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
{% if c <= 32 %}
{% for j in range(c) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR2 {{ f }}{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
 {% if not loop.last %}LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;{% endif %}
{% endfor %}
{% else %}
{{ label }}_chunk:
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR2 {{ f }} ; DEC LR15 1 ; BEQ LR15 CR1 {{ label }}_next ;;
 LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; B {{ label }}_chunk ;;
{% endif %}
{{ label }}_next:
 BGE.S LR2 LR14 {{ label }}_end ;;
 LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; B {{ label }}_position ;;
{{ label }}_end:
{% endif %}
{% endmacro %}
{% macro feature(label, second) %}
 SET LR3 LR6 ;;
{% if c <= 4 %}
{# Keep the complete weight vector resident across all positions. #}
{% for slot in slots[:c] %}
 LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1 ;;
{% endfor %}
{% endif %}
{% if second and head %}
 {{ segment(label ~ '_head', r, head) }}
 {% if r + head == 128 %}{{ store(cr.full) }}{% endif %}
{% endif %}
{% set remaining = mpos - (head if second else 0) %}
{% set rows = remaining // 128 %}
{% if rows %}
{% if rows > 1 %}
 SET LR5 CR0 ;;
 {% for i in range((rows + 254) // 255) %}INC LR5 {{ [255, rows - 255*i] | min }} ;;{% endfor %}
{% endif %}
{{ label }}_rows:
 {{ segment(label ~ '_body', 0, 128) }}
 {{ store(cr.full) }}
{% if rows > 1 %}DEC LR5 1 ; BNE LR5 CR1 {{ label }}_rows ;;{% endif %}
{% endif %}
{% if remaining % 128 %}
 {{ segment(label ~ '_tail', 0, remaining % 128) }}
{% endif %}
{% if second and 2 * r % 128 %}{{ store(cr.tail) }}{% endif %}
{% if c > 4 %} ADD LR4 LR4 {{ cr.width }} ;;{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 {{ cr.minusone }} ;;
 INC LR1 128 ; SET LR7 {{ cr.minusone }} ; SET LR9 {{ cr.batch_count }} ;;
{% if c <= 4 %}
 ADD LR8 LR1 LR1 ;;
 ADD LR15 LR8 LR1 ;;
{% endif %}
batch:
 SET LR11 {{ cr.complete_pairs }} ; SET LR4 {{ cr.minusone }} ; SET LR10 {{ cr.minusone }} ;;
{% if n // 2 %}
pair:
 {{ feature('first', false) }}
 {{ feature('second', true) }}
 DEC LR11 1 ; BNE LR11 CR1 pair ;;
{% endif %}
{% if n % 2 %}
 {{ feature('odd', false) }}
 {% if r %}{{ store(cr.odd_tail) }}{% endif %}
{% endif %}
 SET LR6 LR3 ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
 HALT ;;
