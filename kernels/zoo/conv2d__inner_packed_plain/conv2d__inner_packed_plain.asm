{% set qi = cr.qf_in0 ~ '.L' %}
{% set w = in0_d3 %}
{% set tail = cr.ds ~ ('.H' if out0_d1 % 128 else '.L') %}
{% macro bump(reg, delta) %}
{% for k in range(0, delta | abs, 255) %}
 {{ 'INC' if delta > 0 else 'DEC' }} {{reg}} {{[255, (delta | abs) - k] | min}} ;;
{% endfor %}
{% endmacro %}
{% macro tap(dy,dx) %}
{% set tag = (dy+1) ~ '_' ~ (dx+1) %}
{% if dy == -1 %}BEQ LR3 CR0 skip_{{tag}} ;;{% endif %}
{% if dy == 1 and (out0_d2-1)*stride+1 >= in0_d2 %}BEQ LR3 {{cr.edges}}.H skip_{{tag}} ;;{% endif %}
{% if dx == -1 %}BEQ LR4 CR0 skip_{{tag}} ;;{% endif %}
{% if dx == 1 and (out0_d3-1)*stride+1 >= w %}BEQ LR4 {{cr.edges}}.L skip_{{tag}} ;;{% endif %}
 SET LR8 LR1 ; SET LR9 LR2 ; SET LR10 CR0 ;;
 {% set delta = dy*w+dx %}
 {{bump('LR9',delta)}}
 {% if delta < 0 %}
 BGE.S LR9 CR0 mapped_{{tag}} ;;
 INC LR9 128 ; DEC LR8 1 ;;
 {% elif delta > 0 %}
 {% for k in range((delta+127)//128) %}
 BLT.S LR9 LR14 mapped_{{tag}} ;;
 DEC LR9 128 ; INC LR8 1 ;;
 {% endfor %}
 {% endif %}
 mapped_{{tag}}:
 LD.MULT R0 LR8 {{cr.in0}} ; DEC LR7 1 ;;
 LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1 ;;
 {# The low digit uses the current input while the next channel is loaded. #}
 {% if in0_d1 > 1 %}
 mac_{{tag}}:
 MULT.RC.VE LR0 LR9 0 LR0 {{cr.ds}}.L {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1 ;;
 MULT.RC.VE LR0 LR9 0 LR0 {{cr.ds}}.L {{qi}} ; ACC.ADD ; LD.MULT R0 LR8 {{cr.in0}} ; ADD LR8 LR8 {{cr.pitch}}.L ; INC LR10 1 ;;
 LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1 ; BLT.S LR10 {{cr.pitch}}.H mac_{{tag}} ;;
 {% endif %}
 MULT.RC.VE LR0 LR9 0 LR0 {{cr.ds}}.L {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1 ;;
 MULT.RC.VE LR0 LR9 0 LR0 {{cr.ds}}.L {{qi}} ; ACC.ADD ; INC LR7 1 ;;
 {% if dx or dy %}
 B done_{{tag}} ;;
 skip_{{tag}}:
 ADD LR7 LR7 {{cr.block}}.H ;;
 done_{{tag}}:
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR14 CR0 ; SET LR6 CR0 ;;
 INC LR14 128 ; SET LR12 CR0 ;;
 block:
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR5 LR12 ;;
 row:
 SET LR4 CR0 ;;
 pixel:
 SUB LR7 LR6 CR1 ;;
 LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{qi}} ; ACC.ADD ; INC LR7 1 ;;
 {% for dy in range(-padding, kh-padding) %}{% for dx in range(-padding, kw-padding) %}{{tap(dy,dx)}}{% endfor %}{% endfor %}
 {% if tail.endswith('.H') and out0_d1 > 128 %}
 BEQ LR12 {{cr.counts}}.H store_tail ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; B stored ;;
 store_tail:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 stored:
 INC LR5 {{(out0_d1+127)//128}} ; INC LR2 {{stride}} ; INC LR4 1 ;;
 BLT.S LR2 LR14 next_col ;;
 DEC LR2 128 ; INC LR1 1 ;;
 next_col:
 BLT.S LR4 {{cr.edges}}.L pixel ;;
 {# The column loop uses an inclusive last-column bound; visit it too. #}
 BEQ LR4 {{cr.edges}}.L pixel ;;
 {% set advance = stride*(w-out0_d3) %}
 {{bump('LR2', advance)}}
 {% if advance < 0 %}
 BGE.S LR2 CR0 next_row ;;
 INC LR2 128 ; DEC LR1 1 ;;
 {% endif %}
 {% for k in range((advance+127)//128) %}
 BLT.S LR2 LR14 next_row ;;
 DEC LR2 128 ; INC LR1 1 ;;
 {% endfor %}
 next_row:
 INC LR3 1 ;;
 BLT.S LR3 {{cr.edges}}.H row ;;
 BEQ LR3 {{cr.edges}}.H row ;;
 INC LR12 1 ; ADD LR6 LR6 {{cr.block}}.L ;;
 BLT.S LR12 {{cr.counts}}.L block ;;
 HALT ;;
