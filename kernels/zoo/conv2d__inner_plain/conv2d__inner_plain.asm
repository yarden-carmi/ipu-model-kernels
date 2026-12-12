{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.scalar_ds ~ '.L' %}
{% set vector = stride == 1 and in0_d3 <= 128 and out0_d3 <= 128 and padding <= 3 and kw - 1 - padding <= 3 %}
{% macro dot(bias=false, first=false) %}
{% if bias %}MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}}{% elif vector %}MULT.RC.VE LR8 LR14 0 LR10 {{full}} {{qi}}{% else %}MULT.RC.VE LR14 LR10 0 LR0 {{full}} {{qi}}{% endif %}
 ; {% if vector %}ACC.ADD{% else %}AGG.SUM{% endif %}{% if first %}.FIRST{% endif %}{% if not vector %} LR11 {{one}}{% endif %}
{% endmacro %}
{% macro vector_channels(label) %}
 SET LR6 {{cr.plane_rows}} ;;
 {{label}}:
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; SET LR8 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
 LD.MULT R0 LR5 {{cr.weights}} {% if padding %}; DEC LR8 {{padding}} ; INC LR10 {{padding}}{% endif %} ;;
 {% for x in range(kw) %}
 {{dot()}}{% if loop.first %} ; LD.MULT R1 LR5 {{cr.weights}} ; INC LR5 1{% else %} ; INC LR8 1 ; DEC LR10 1 ; DEC LR14 {{127 if x % 4 else 115}}{% endif %} ;;
 {{dot()}} ; INC LR14 128{% if loop.last %} ; INC LR5 1 ; ADD LR9 LR9 {{cr.plane_rows}}{% endif %} ;;
 {% endfor %}
 ADD LR6 LR6 {{cr.plane_rows}} ; BLT.S LR6 {{cr.input_rows}} {{label}} ;;
{% endmacro %}
{% macro vector_tap(y) %}
 {% set low = y < padding %}
 {% set high = out0_d2 - 1 - padding + y >= in0_d2 %}
 {% if low or high %}
 SET LR15 LR2 ;;
 {% if y %}INC LR15 {{y}} ;;{% endif %}
 {% if low %}BLT.S LR15 CR0 skip_y{{y}} ;;{% endif %}
 {% if high %}BGE.S LR15 {{cr.input_hw}}.L skip_y{{y}} ;;{% endif %}
 {% endif %}
 SET LR9 LR7 ;;
 {% if y %}INC LR9 {{y}} ;;{% endif %}
 {{vector_channels('vector_channel' ~ y)}}
 {% if low or high %}
 B next_y{{y}} ;;
 skip_y{{y}}:
 ADD LR5 LR5 {{cr.scalar_ds}}.H ;;
 next_y{{y}}:
 {% endif %}
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 SET LR12 CR0 ; DEC LR3 1 ;;
channel_loop:
 SET LR2 CR0 ; SET LR7 {{cr.origin}} ;;
 {% if padding %}DEC LR2 {{padding}} ;;{% endif %}
y_loop:
 {% if not vector %}
 SET LR1 CR0 ; SET LR11 CR0 ;;
 {% if padding %}DEC LR1 {{padding}} ;;{% endif %}
x_loop:
 {% endif %}
 SET LR5 LR4 ;{% if not vector %} SET LR6 CR0 ; SET LR13 LR7 ;{% endif %} ;;
 LD.MULT R0 LR5 {{cr.weights}} ;;
 {{dot(true,true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} ; INC LR5 1 ;;
 {% if vector %}
 {% if kh <= 8 %}
 {% for y in range(kh) %}{{vector_tap(y)}}{% endfor %}
 {% else %}
 {# The same tap loop, with a runtime vertical offset for tall filters. #}
 SET LR13 LR7 ; SET LR15 LR2 ; SET LR1 LR2 ;;
 INC LR1 {{kh-1}} ;;
 vector_ky:
 SET LR9 LR13 ;;
 BLT.S LR15 CR0 vector_skip ;;
 BGE.S LR15 {{cr.input_hw}}.L vector_skip ;;
 {{vector_channels('vector_ci')}}
 B vector_next ;;
 vector_skip:
 ADD LR5 LR5 {{cr.scalar_ds}}.H ;;
 vector_next:
 INC LR13 1 ; INC LR15 1 ; BLT.S LR15 LR1 vector_ky ;;
 {% endif %}
 {% else %}
input_channel:
 SET LR15 LR2 ; SET LR9 LR13 ;;
ky_loop:
 {% if padding %}BLT.S LR15 CR0 skip_y ;;{% endif %}
 {% if (out0_d2-1)*stride-padding+kh-1 >= in0_d2 %}BGE.S LR15 {{cr.input_hw}}.L skip_y ;;{% endif %}
 SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
 INC LR14 128 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ;;
 {% for x in range(kw) %}
 SET LR8 LR1 ; SET LR14 CR0 ;;
 {% if x %}INC LR8 {{x}} ; INC LR14 {{16*(x//4)+x%4}} ;;{% endif %}
 {% if x < padding %}BLT.S LR8 CR0 skip_x{{x}} ;;{% endif %}
 {% if (out0_d3-1)*stride-padding+x >= in0_d3 %}BGE.S LR8 {{cr.input_hw}}.H skip_x{{x}} ;;{% endif %}
 SET LR10 LR8 ; SET LR8 LR9 ;;
 {% if in0_d3 > 128 %}
 x_address{{x}}:
 BLT.S LR10 {{cr.limits}}.H x_load{{x}} ;;
 INC LR8 1 ; DEC LR10 128 ; B x_address{{x}} ;;
 x_load{{x}}:
 {% endif %}
 LD.MULT R0 LR8 {{cr.in0}} ;;
 {{dot()}} ;;
 {{dot()}} ; INC LR14 128 ;;
 skip_x{{x}}:
 {% endfor %}
 INC LR5 1 ;;
 {% if padding or (out0_d2-1)*stride-padding+kh-1 >= in0_d2 %}
 B next_y ;;
 skip_y:
 INC LR5 2 ;;
 next_y:
 {% endif %}
 {% if kh > 1 %}
 SET LR8 LR2 ;;
 INC LR8 {{kh-1}} ;;
 INC LR15 1 ; INC LR9 {{row_delta}} ; BLT.S LR15 LR8 ky_loop ;;
 {% endif %}
 ADD LR13 LR13 {{cr.plane_rows}} ; ADD LR6 LR6 {{cr.plane_rows}} ;;
 BLT.S LR6 {{cr.input_rows}} input_channel ;;
 INC LR1 {{stride}} ;;
 BGE.S LR1 {{cr.ends}}.H end_line ;;
 INC LR11 1 ;;
 BLT.S LR11 {{cr.limits}}.H x_loop ;;
 {{store(full)}}
 SET LR11 CR0 ; B x_loop ;;
 end_line:
 {% endif %}
 {{store(cr.full ~ '.H')}}
 ADD LR7 LR7 {{cr.stride_rows}} ; INC LR2 {{stride}} ;;
 BLT.S LR2 {{cr.ends}}.L y_loop ;;
 SET LR4 LR5 ; INC LR12 1 ;;
 BLT.S LR12 {{cr.limits}}.L channel_loop ;;
 HALT ;;
