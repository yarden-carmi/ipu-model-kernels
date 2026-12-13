{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set fast = false %}
{% macro dot(bias=false, first=false) %}
{% if bias %}MULT.EE LR0 CR1 0 LR0 {{cr.full}}.H {{qi}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR11 {{cr.full}}.H{% else %}MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}}{% endif %}
{% endmacro %}
{% macro chunk(count=false) %}
 LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR10 1 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} {% if count %}; INC LR15 1{% endif %} ;;
{% endmacro %}
{# The fourth digit consumes the current input and preloads the next tap.
   Advance the input address while loading the first coefficient digit. #}
{% macro interior_tap(x, last) %}
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ; {% if x == 2 and not last %}ADD LR14 LR14 {{cr.kernel_hw}}.L{% elif not last %}INC LR14 1{% endif %} ;;
 {% for digit in range(3) %}
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {% endfor %}
 {{dot()}} ; {% if last %}INC LR11 1{% if stride == 1 %} ; INC LR6 1 ; INC LR1 1{% endif %}{% else %}LD.MULT.CYCLIC LR14 {{cr.in0}} LR0{% endif %} ;;
{% endmacro %}
{% macro bias_pixel(interior=false) %}
 {% if fast %}
 SET LR5 LR8 ; {% if interior %}SET LR14 LR6 ; LD.MULT.CYCLIC LR6 {{cr.in0}} LR0{% else %}SET LR13 LR6{% endif %} ;;
 {% else %}
 SET LR5 LR4 ; SET LR8 CR0 ; SET LR13 LR6 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true,true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} {% if interior %}; LD.MULT.CYCLIC LR13 {{cr.in0}} LR0 ; SET LR14 LR13{% endif %} ;;
 {% endif %}
{% endmacro %}
{% macro bias_block() %}
 {# Initialize all spatial lanes with the same four bias digits. #}
 SET LR10 LR4 ;;
 LD.MULT R0 LR10 {{cr.weights}} ; INC LR10 1 ;;
 {% for digit in range(4) %}
 MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if not loop.last %} ; LD.MULT R0 LR10 {{cr.weights}} ; INC LR10 1{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro flush(pending) %}
 BLT.S LR11 {{cr.limits}}.H {{pending}} ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; SET LR11 CR0 ;;
 INC LR3 1 ;;
 {% if fast %}{{bias_block()}}{% endif %}
 {{pending}}:
{% endmacro %}
{% macro step_x() %}
 {% for i in range(stride) %}INC LR6 {{chunks}} {% if loop.last %}; INC LR1 {{stride}}{% endif %} ;;{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 SET LR12 CR0 ;;
 DEC LR4 1 ;;
channel_loop:
 SET LR1 CR0 ; SET LR7 {{cr.origin}} ;;
 {% if fast %}SET LR8 LR4 ;; INC LR8 4 ;;{% endif %}
 {% if padding %}DEC LR1 {{padding}} ;;{% endif %}
y_loop:
 SET LR2 CR0 ; SET LR6 LR7 ; SET LR11 CR0 ;;
 {% if padding %}DEC LR2 {{padding}} ;;{% endif %}
 {% if fast %}{{bias_block()}}{% endif %}
x_loop:
{% if false %}
 BLT.S LR2 CR0 edge_pixel ;;
 BLT.S LR1 CR0 edge_pixel ;;
 SET LR10 LR2 ;;
 INC LR10 2 ;;
 BGE.S LR10 {{cr.input_hw}}.L edge_pixel ;;
 BGE.S LR1 {{cr.kernel_hw}}.H edge_pixel ;;
 {# Y is invariant along the strip; only check the right edge on the backedge. #}
 interior_x:
 {{bias_pixel(true)}}
 {% for y in range(3) %}
 {% for x in range(3) %}
 {{interior_tap(x, y == 2 and x == 2)}}
 {% endfor %}
 {% endfor %}
 {{flush('interior_pending')}}
 {% if stride != 1 %}{{step_x()}}{% endif %}
  BLT.S LR1 {{cr.kernel_hw}}.H interior_x ;;
  BGE.S LR1 {{cr.ends}}.H row_done ;;
 edge_pixel:
 {{bias_pixel()}}
{% for y in range(3) %}
 SET LR10 LR2 ;;
 {% if y %}INC LR10 {{y}} ;;{% endif %}
 BLT.S LR10 CR0 sy{{y}} ;;
 BGE.S LR10 {{cr.input_hw}}.L sy{{y}} ;;
 SET LR14 LR13 ;;
 {% for x in range(3) %}
 SET LR10 LR1 ;;
 {% if x %}INC LR10 {{x}} ;;{% endif %}
 BLT.S LR10 CR0 sx{{y}}_{{x}} ;;
 BGE.S LR10 {{cr.input_hw}}.H sx{{y}}_{{x}} ;;
 LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; INC LR14 1 ; B nx{{y}}_{{x}} ;;
 sx{{y}}_{{x}}:
  INC LR5 4 ; INC LR14 1 ;;
 nx{{y}}_{{x}}:
 {% endfor %}
 B ny{{y}} ;;
 sy{{y}}:
 ADD LR5 LR5 {{cr.tail}}.H ;;
 ny{{y}}:
 ADD LR13 LR13 {{cr.row_delta}} {% if y == 2 %}; INC LR11 1{% endif %} ;;
 {% endfor %}
{% else %}
 {{bias_pixel()}}
 {% if kh <= 3 and kw <= 3 %}
 {% for y in range(kh) %}
 SET LR10 LR2 ; SET LR14 LR13 ;;
 {% if y %}INC LR10 {{y}} ;;{% endif %}
 BLT.S LR10 CR0 sy_{{y}} ;;
 BGE.S LR10 {{cr.input_hw}}.L sy_{{y}} ;;
 {% for x in range(kw) %}
 SET LR10 LR1 ; SET LR15 CR0 ;;
 {% if x %}INC LR10 {{x}} ;;{% endif %}
 BLT.S LR10 CR0 sx_{{y}}_{{x}} ;;
 BGE.S LR10 {{cr.input_hw}}.H sx_{{y}}_{{x}} ;;
 SUB LR10 LR14 CR1 ;;
 {% for c in range(chunks) %}{{chunk()}}{% endfor %}
 B nx_{{y}}_{{x}} ;;
 sx_{{y}}_{{x}}:
 ADD LR5 LR5 {{cr.dot_steps}}.H ;;
 nx_{{y}}_{{x}}:
  INC LR14 {{chunks}} ;;
 {% endfor %}
 B ny_{{y}} ;;
 sy_{{y}}:
 ADD LR5 LR5 {{cr.tail}}.H ;;
 ny_{{y}}:
  ADD LR13 LR13 {{cr.row_delta}} ;;
 {% endfor %}
 {% else %}
ky_loop:
 ADD LR10 LR2 LR8 ; SET LR9 CR0 ; SET LR14 LR13 ;;
 BLT.S LR10 CR0 skip_y ;;
 BGE.S LR10 {{cr.input_hw}}.L skip_y ;;
kx_loop:
 ADD LR10 LR1 LR9 ; SET LR15 CR0 ;;
 BLT.S LR10 CR0 skip_x ;;
 BGE.S LR10 {{cr.input_hw}}.H skip_x ;;
 SUB LR10 LR14 CR1 ;;
 {% if chunks <= 32 %}
 {% for c in range(chunks) %}
 {{chunk()}}
 {% endfor %}
 {% else %}
chunk_loop:
 {{chunk(true)}}
 BLT.S LR15 {{cr.dot_steps}}.L chunk_loop ;;
 {% endif %}
 B next_x ;;
skip_x:
 ADD LR5 LR5 {{cr.dot_steps}}.H ;;
next_x:
  INC LR9 1 ; INC LR14 {{chunks}} ;;
 BLT.S LR9 {{cr.kernel_hw}}.H kx_loop ;;
 B next_y ;;
skip_y:
 ADD LR5 LR5 {{cr.tail}}.H ;;
next_y:
  INC LR8 1 ; ADD LR13 LR13 {{cr.row_delta}} ;;
 BLT.S LR8 {{cr.kernel_hw}}.L ky_loop ;;
 {% endif %}
{% endif %}
 INC LR11 1 ;;
  {% if out0_d3 > 128 %}{{flush('row_pending')}}{% endif %}
  {% for i in range(stride) %}ADD LR6 LR6 {{cr.row_delta}} ;;{% endfor %}
 INC LR2 {{stride}} ;;
 BLT.S LR2 {{cr.ends}}.L x_loop ;;
 row_done:
  {% if out0_d3 % 128 %}ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ;;{% endif %}
  {% for i in range(stride) %}INC LR7 {{chunks}} ;;{% endfor %}
 INC LR1 {{stride}} ;;
 BLT.S LR1 {{cr.ends}}.H y_loop ;;
 SET LR4 LR5 ; INC LR12 1 ;;
 BLT.S LR12 {{cr.limits}}.L channel_loop ;;
 HALT ;;
