{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.sizes ~ '.L' %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
{% endmacro %}
{% macro dot(ra) %}
 MULT.RC.VV LR0 {{ra}} 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}}
{% endmacro %}
{% macro tap() %}
 {% for c in range(chunks) %}
 LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
 LD.MULT R0 LR5 {{cr.weights}} ;;
 {{dot('R0')}} ; INC LR5 1 ; LD.MULT R1 LR5 {{cr.weights}} ;;
 {{dot('R1')}} ; INC LR5 1 ; {% if loop.last %}ADD LR14 LR14 {{cr.xstep}}{% else %}INC LR14 1{% endif %} ;;
 {% endfor %}
 {% if chunks > 1 %}DEC LR14 {{chunks - 1}} ;;{% endif %}
{% endmacro %}
{% macro unrolled_3x3() %}
 {% for x in range(3) %}
 {% set xlo = x < padding %}
 {% set xhi = (out0_d3-1)*stride-padding+x >= in0_d3 %}
 {% if xlo or xhi %}
 SET LR8 LR1 ;;
 {% if x %}INC LR8 {{x}} ;;{% endif %}
 {% if xlo %}BLT.S LR8 CR0 sx{{x}} ;;{% endif %}
 {% if xhi %}BGE.S LR8 {{cr.bounds}}.H sx{{x}} ;;{% endif %}
 {% endif %}
 SET LR14 LR13 ;;
 {% for y in range(3) %}
 {% set ylo = y < padding %}
 {% set yhi = (out0_d2-1)*stride-padding+y >= in0_d2 %}
 {% if ylo or yhi %}
 SET LR9 LR2 ;;
 {% if y %}INC LR9 {{y}} ;;{% endif %}
 {% if ylo %}BLT.S LR9 CR0 sy{{x}}_{{y}} ;;{% endif %}
 {% if yhi %}BGE.S LR9 {{cr.bounds}}.L sy{{x}}_{{y}} ;;{% endif %}
 {% endif %}
 {{tap()}}
 {% if ylo or yhi %}
 B ny{{x}}_{{y}} ;;
 sy{{x}}_{{y}}:
 INC LR5 {{2*chunks}} ; ADD LR14 LR14 {{cr.skip}}.H ;;
 ny{{x}}_{{y}}:
 {% endif %}
 {% endfor %}
 {% if xlo or xhi %}
 B nx{{x}} ;;
 sx{{x}}:
 ADD LR5 LR5 {{cr.skip}}.L ;;
 nx{{x}}:
 {% endif %}
 {% if x != 2 %}INC LR13 {{chunks}} ;;{% endif %}
 {% endfor %}
{% endmacro %}
 {# Keep the channel dot product, but accumulate consecutive x positions
    into output lanes. Each slab packs two y rows of the same channel. #}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 DEC LR3 1 ;;
 channel_loop:
 SET LR2 CR0 ; SET LR6 CR0 ;;
 {% for i in range(padding) %}SUB LR6 LR6 {{cr.xstep}} ;; DEC LR6 {{chunks}} ;;{% endfor %}
 {% if padding %}DEC LR2 {{padding}} ;;{% endif %}
 slab_loop:
 SET LR11 CR0 ; SET LR12 CR0 ;;
 y_loop:
 SET LR1 CR0 ; SET LR7 LR6 ;;
 {% if padding %}DEC LR1 {{padding}} ;;{% endif %}
 pixel_loop:
 {% if out0_d2 % 2 %}BGE.S LR2 {{cr.limits}}.L zero_pixel ;;{% endif %}
 SET LR5 LR4 ; SET LR8 LR1 ; SET LR13 LR7 ;;
 {% if bias %}
 LD.MULT R0 LR5 {{cr.weights}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM.FIRST LR11 {{full}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; INC LR5 1 ;;
 {% else %}
 MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; AGG.SUM.FIRST LR11 {{full}} ; INC LR5 2 ;;
 {% endif %}
 {% if kh == 3 and kw == 3 %}
 {{unrolled_3x3()}}
 {% else %}
 kx_loop:
 BLT.S LR8 CR0 skip_x ;;
 BGE.S LR8 {{cr.bounds}}.H skip_x ;;
 SET LR9 LR2 ; SET LR14 LR13 ; SET LR10 CR0 ;;
 ky_loop:
 BLT.S LR9 CR0 skip_y ;;
 BGE.S LR9 {{cr.bounds}}.L skip_y ;;
 {{tap()}}
 B next_y ;;
 skip_y:
 INC LR5 {{2*chunks}} ; ADD LR14 LR14 {{cr.skip}}.H ;;
 next_y:
 INC LR9 1 ; INC LR10 1 ;;
 BLT.S LR10 {{cr.kernel}}.L ky_loop ;;
 B next_x ;;
 skip_x:
 ADD LR5 LR5 {{cr.skip}}.L ;;
 next_x:
 INC LR8 1 ; INC LR13 {{chunks}} ;;
 SUB LR10 LR8 LR1 ;;
 BLT.S LR10 {{cr.kernel}}.H kx_loop ;;
 {% endif %}
 {% if out0_d2 % 2 %}
 B pixel_done ;;
 zero_pixel:
 MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; AGG.SUM.FIRST LR11 {{full}} ;;
 pixel_done:
 {% endif %}
 INC LR11 1 ; INC LR1 {{stride}} ; INC LR7 {{[stride * chunks, 255]|min}} ;;
 {% if stride * chunks > 255 %}INC LR7 {{stride * chunks - 255}} ;;{% endif %}
 {% if out0_d3 >= 64 %}
 BLT.S LR11 {{cr.row_controls}}.L no_full_store ;;
 {{store(full)}}
 SET LR11 CR0 ;;
 no_full_store:
 {% endif %}
 BLT.S LR1 {{cr.limits}}.H pixel_loop ;;
 INC LR2 {{stride}} ; INC LR12 1 ; SET LR10 CR0 ;;
 {% for i in range(stride) %}ADD LR6 LR6 {{cr.skip}}.H ;;{% endfor %}
 INC LR10 2 ;;
 BLT.S LR12 LR10 y_loop ;;
 {% if (2 * out0_d3) % 128 %}
 {{store(cr.sizes ~ '.H')}}
 {% endif %}
 BLT.S LR2 {{cr.limits}}.L slab_loop ;;
 ADD LR4 LR4 {{cr.weight_step}} ;;
 BLT.S LR4 {{cr.last}} channel_loop ;;
 HALT ;;
