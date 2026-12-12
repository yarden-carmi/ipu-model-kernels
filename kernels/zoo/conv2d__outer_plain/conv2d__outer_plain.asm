{# Packed-pixel dot path: one accumulator lane per (height, channel).
   Carry that lane cursor across pixels, flushing only at row boundaries. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro dot(first=false, bias=false) %}
 {% if bias %}
 MULT.EE LR0 CR1 0 LR0 {{cr.full}}.H {{qi}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR11 {{cr.full}}.H
 {% else %}
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}}
 {% endif %}
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; SET LR11 CR0 ;;
 INC LR3 1 ;;
{% endmacro %}
{% if packed_fast %}
{# Each tap vector stays resident while the dot pipeline sweeps all
   output channels. A pair of scanlines shares the accumulator row. #}
{% macro sweep(slot) %}
 SET LR5 CR0 ; SET LR15 CR0 ; SET LR11 CR0 ;;
 INC LR15 {{64 * slot + 63}} ; {% if slot %}INC LR11 64 ;{% endif %} DEC LR5 1 ;;
 DEC LR11 1 ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
bias_{{slot}}:
 {{dot(true,true)}} ; INC LR11 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.weights}} ;;
 {{dot(false,true)}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.weights}} ; BLT.S LR11 LR15 bias_{{slot}} ;;
 SET LR13 LR7 ; SET LR8 LR2 ; DEC LR5 1 ;;
 {% for y in range(3) %}
 BLT.S LR8 CR0 skip_y_{{slot}}_{{y}} ;;
 BGE.S LR8 {{cr.input_hw}}.L skip_y_{{slot}}_{{y}} ;;
 SET LR14 LR13 ; SET LR9 LR1 ;;
 {% for x in range(3) %}
 BLT.S LR9 CR0 skip_x_{{slot}}_{{y}}_{{x}} ;;
 BGE.S LR9 {{cr.input_hw}}.H skip_x_{{slot}}_{{y}}_{{x}} ;;
 SET LR11 CR0 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
 {% if slot %}INC LR11 64 ;;{% endif %}
 DEC LR11 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.weights}} ;;
tap_{{slot}}_{{y}}_{{x}}:
 {{dot()}} ; INC LR11 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.weights}} ;;
 {{dot()}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.weights}} ; BLT.S LR11 LR15 tap_{{slot}}_{{y}}_{{x}} ;;
 DEC LR5 1 ; B next_x_{{slot}}_{{y}}_{{x}} ;;
skip_x_{{slot}}_{{y}}_{{x}}:
 INC LR5 128 ;;
next_x_{{slot}}_{{y}}_{{x}}:
 INC LR9 1 ; INC LR14 1 ;;
 {% endfor %}
 B next_y_{{slot}}_{{y}} ;;
skip_y_{{slot}}_{{y}}:
 INC LR5 192 ;;
 INC LR5 192 ;;
next_y_{{slot}}_{{y}}:
 INC LR8 1 ; ADD LR13 LR13 {{cr.row_delta}} ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 {{cr.origin}} ;;
 SET LR1 CR0 ;;
 {% if padding %}DEC LR1 {{padding}} ;;{% endif %}
fast_x:
 SET LR2 CR0 ; SET LR7 LR6 ;;
 {% if padding %}DEC LR2 {{padding}} ;;{% endif %}
fast_y:
 {{sweep(0)}}
 INC LR2 1 ; ADD LR7 LR7 {{cr.row_delta}} ;;
 {% if out0_d2 % 2 %}BGE.S LR2 {{cr.ends}}.L fast_tail ;;{% endif %}
 {{sweep(1)}}
 {{store(full)}}
 INC LR2 1 ; ADD LR7 LR7 {{cr.row_delta}} ;;
 BLT.S LR2 {{cr.ends}}.L fast_y ;;
 {% if out0_d2 % 2 %}
 B fast_next_x ;;
fast_tail:
 {{store(cr.tail ~ '.L')}}
fast_next_x:
 {% endif %}
 INC LR1 1 ; INC LR6 1 ;;
 BLT.S LR1 {{cr.ends}}.H fast_x ;;
 HALT ;;
{% else %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 {{cr.origin}} ;;
 SET LR1 CR0 ; SET LR11 CR0 ;;
 {% if padding %}DEC LR1 {{padding}} ;;{% endif %}
x_loop:
 SET LR2 CR0 ; SET LR7 LR6 ;;
 {% if padding %}DEC LR2 {{padding}} ;;{% endif %}
y_loop:
 SET LR4 CR0 ; SET LR5 CR0 ;;
 DEC LR5 1 ;;
channel_loop:
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ; SET LR8 CR0 ; SET LR13 LR7 ;;
 {{dot(true,true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(false,true)}} ;;
ky_loop:
 ADD LR10 LR2 LR8 ; SET LR9 CR0 ; SET LR14 LR13 ;;
 BLT.S LR10 CR0 skip_y ;;
 BGE.S LR10 {{cr.input_hw}}.L skip_y ;;
kx_loop:
 ADD LR10 LR1 LR9 ; SET LR15 CR0 ;;
 BLT.S LR10 CR0 skip_x ;;
 BGE.S LR10 {{cr.input_hw}}.H skip_x ;;
 SUB LR10 LR14 CR1 ;;
chunk_loop:
 LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR10 1 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; INC LR15 1 ;;
 BLT.S LR15 {{cr.dot_steps}}.L chunk_loop ;;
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
 INC LR4 1 ; INC LR11 1 ;;
 BLT.S LR11 {{cr.limits}}.H row_pending ;;
 {{store(full)}}
row_pending:
 BLT.S LR4 {{cr.limits}}.L channel_loop ;;
 {% for i in range(stride) %}ADD LR7 LR7 {{cr.row_delta}} ;;{% endfor %}
 INC LR2 {{stride}} ;;
 BLT.S LR2 {{cr.ends}}.L y_loop ;;
 {% if out0_d2 * cout % 128 %}{{store(cr.tail ~ '.L')}}{% endif %}
 {% if stride * chunks > 255 %}INC LR6 255 ;;{% endif %}
 INC LR1 {{stride}} ; INC LR6 {{stride * chunks - (255 if stride * chunks > 255 else 0)}} ;;
 BLT.S LR1 {{cr.ends}}.H x_loop ;;
 HALT ;;
{% endif %}
