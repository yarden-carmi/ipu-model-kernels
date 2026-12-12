{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.work_qf ~ '.L' %}
{% set qs = cr.work_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set ip = (in0_d2 + 127) // 128 %}
{% set op = (out0_d2 + 127) // 128 %}
{% set scalar = kh - 1 - padding > 3 %}

{% macro bias_init() %}
 SET LR11 CR0 ; SET LR6 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
 INC LR11 130 ; INC LR6 1 ; LD.MASK LR11 {{cr.masks}} ;;
 MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.weights}} ;;
 MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR6 1 ;;
{% endmacro %}

{# Original stencil with x as the row axis and y as the lane axis. #}
{% macro stencil(tag, fixed=none) %}
 {{bias_init()}}
 SET LR11 LR5 ; SET LR7 LR3 ; ADD LR8 LR4 LR5 ;;
 INC LR11 131 ; LD.MASK LR11 {{cr.masks}} ;;
x_{{tag}}:
 BLT.S LR7 CR0 skip_{{tag}} ; SET LR9 LR8 ; ADD LR10 LR6 {{cr.coeff_step}}.H ;;
 BGE.S LR7 {{cr.width}}.L skip_{{tag}} ;;
channel_{{tag}}:
 LD.MULT R0 LR6 {{cr.weights}} ; SET LR15 CR0 ;;
 {# Loads only for chunks belonging to this input channel. The per-tap
    mask suppresses any cyclic slot that was not loaded. #}
 {% if padding and fixed != 0 %}
 {% if fixed is none %}
 BEQ LR5 CR0 no_prev_{{tag}} ; SUB LR11 LR9 CR1 ; DEC LR15 {{padding}} ;;
 SET LR14 {{cr.plane}}.L ;;
 INC LR14 1 ;;
 BGE.S LR5 LR14 no_prev_{{tag}} ;;
 {% else %}
 SUB LR11 LR9 CR1 ; DEC LR15 {{padding}} ;;
 {% endif %}
 LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;
no_prev_{{tag}}:
 {% elif padding %}
 DEC LR15 {{padding}} ;;
 {% endif %}
 {% if fixed is none %}
 BGE.S LR5 {{cr.plane}}.L no_center_{{tag}} ;;
 {% endif %}
 {% if fixed is none or fixed < ip %}
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
 {% endif %}
no_center_{{tag}}:
 {% if kh > padding + 1 and ip > 1 and (fixed is none or fixed < ip - 1) %}
 {% if fixed is none %}
 BGE.S LR5 {{cr.plane}}.H no_next_{{tag}} ; ADD LR11 LR9 CR1 ;;
 {% else %}
 ADD LR11 LR9 CR1 ;;
 {% endif %}
 LD.MULT.CYCLIC LR11 {{cr.in0}} LR12 ;;
no_next_{{tag}}:
 {% endif %}
 {% for y in range(kh) %}
 {% if loop.first %}SET LR14 CR0 ; INC LR6 1 ;{% else %}INC LR15 1 ; DEC LR14 127 ;{% endif %}
 MULT.RC.VE LR15 LR14 {{y}} LR0 {{full}} {{qi}} ; ACC.ADD {% if loop.first %}; LD.MULT R1 LR6 {{cr.weights}}{% endif %} ;;
 INC LR14 128 ; MULT.RC.VE LR15 LR14 {{y}} LR0 {{full}} {{qi}} ; ACC.ADD {% if loop.last %}; INC LR6 1 ; ADD LR9 LR9 {{cr.plane}}.L {% endif %} ;;
 {% endfor %}
 BLT.S LR6 LR10 channel_{{tag}} ;;
skip_{{tag}}:
 SET LR6 LR10 ;;
after_channels_{{tag}}:
 INC LR7 1 ; ADD LR8 LR8 {{cr.pitch}} ; SET LR11 LR3 ;;
 INC LR11 {{kw}} ;;
 BLT.S LR7 LR11 x_{{tag}} ;;
{% endmacro %}

{# The board cannot open a cyclic window shifted by four through six.
   Use the seed's single-source-lane reduction for those stencil shapes. #}
{% macro scalar_chunk() %}
 {{bias_init()}}
 SET LR5 CR0 ;;
scalar_lane:
 SET LR6 LR2 ; SET LR7 LR3 ; SET LR8 LR4 ;;
 INC LR6 2 ;;
scalar_x:
 BLT.S LR7 CR0 scalar_skip ; SET LR9 LR8 ; ADD LR10 LR6 {{cr.coeff_step}}.H ;;
 BGE.S LR7 {{cr.width}}.L scalar_skip ;;
scalar_channel:
 LD.MULT R0 LR6 {{cr.weights}} ; SET LR13 LR12 ;;
 INC LR6 1 ; LD.MULT R1 LR6 {{cr.weights}} ;;
 {% if padding %}DEC LR13 {{padding}} ;;{% endif %}
 {% for y in range(kh) %}
 BLT.S LR13 CR0 scalar_next_{{y}} ; SET LR11 LR9 ; SET LR14 LR13 ;;
 BGE.S LR13 {{cr.plane}}.H scalar_next_{{y}} ;;
scalar_locate_{{y}}:
 SET LR15 CR0 ;;
 INC LR15 128 ;;
 BLT.S LR14 LR15 scalar_load_{{y}} ;;
 DEC LR14 128 ; INC LR11 1 ; B scalar_locate_{{y}} ;;
scalar_load_{{y}}:
 LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; SET LR15 CR0 ;;
 LD.MASK LR14 {{cr.masks}} {% if y %}; INC LR15 {{y}}{% endif %} ;;
 MULT.RC.VE LR0 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR5 {{full}} ;;
 INC LR15 128 ; MULT.RC.VE LR0 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR5 {{full}} ;;
scalar_next_{{y}}:
 INC LR13 1 ;;
 {% endfor %}
 INC LR6 1 ; ADD LR9 LR9 {{cr.plane}}.L ;;
 BLT.S LR6 LR10 scalar_channel ;;
scalar_skip:
 SET LR6 LR10 ; INC LR7 1 ; ADD LR8 LR8 {{cr.pitch}} ;;
 SET LR11 LR3 ;;
 INC LR11 {{kw}} ;;
 BLT.S LR7 LR11 scalar_x ;;
 INC LR12 {{stride}} ; INC LR5 1 ; SET LR11 CR0 ;;
 {% for n in range(0, out0_d2 * stride, 255) %}
 INC LR11 {{[255, out0_d2 * stride - n] | min}} ;;
 {% endfor %}
 BGE.S LR12 LR11 last_chunk ;;
 SET LR11 CR0 ;;
 INC LR11 128 ;;
 BLT.S LR5 LR11 scalar_lane ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.out0}} LR1 ; B output_chunk ; INC LR1 1 ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR1 1 ;;
 SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR12 128 ; INC LR13 192 ;;
 ADD LR13 LR13 LR13 ;;
 {% for p in range(padding) %}SUB LR4 LR4 {{cr.pitch}} ;;{% endfor %}
output_channel:
 SET LR3 CR0 ;;
 {% if padding %}DEC LR3 {{padding}} ;;{% endif %}
output_x:
 SET LR5 CR0 ;;
 {% if scalar %}SET LR12 CR0 ;;{% endif %}
output_chunk:
 {% if scalar %}
 {{scalar_chunk()}}
 {% else %}
 {{stencil('first', 0 if op == 1 else none)}}
 {% if stride == 2 and out0_d2 <= 64 %}
 {% set scratch_act = 'relu' if cin > groups else 'identity' %}
 {% set work = qo if cin > groups else qs %}
 ACTIVATE.QUANTIZE {{scratch_act}} {{full}} {{work}} {{cr.scan}} LR0 ; SET LR14 CR0 ;;
 INC LR14 130 ; LD.MASK LR14 {{cr.masks}} ;;
 LD.MULT.CYCLIC LR0 {{cr.scan}} LR0 ;;
 MULT.RC.VE LR0 CR1 7 LR0 {{full}} {{work}} ; ACC.STRIDE 64 on off LR0 ; INC LR5 1 ;;
 {% elif stride == 2 %}
 ACTIVATE.QUANTIZE identity {{full}} {{qs}} {{cr.scan}} LR0 ; INC LR5 1 ;;
 {{stencil('second', 1 if op == 1 else none)}}
 SET LR14 CR0 ;;
 INC LR14 130 ; LD.MASK LR14 {{cr.masks}} ;;
 SET LR11 CR1 ; ACTIVATE.QUANTIZE identity {{full}} {{qs}} {{cr.scan}} LR11 ; LD.MULT.CYCLIC LR0 {{cr.scan}} LR0 ;;
 LD.MULT.CYCLIC LR11 {{cr.scan}} LR12 ; MULT.RC.VE LR0 CR1 7 LR0 {{full}} {{qs}} ; ACC.STRIDE 64 on off LR0 ;;
 INC LR11 1 ; MULT.RC.VE LR12 CR1 7 LR0 {{full}} {{qs}} ; ACC.STRIDE 64 on off LR11 ;;
 {% endif %}
 INC LR5 1 ; SET LR11 CR0 ;;
 INC LR11 {{op * stride}} ;;
 BGE.S LR5 LR11 last_chunk ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{qo}} {{cr.out0}} LR1 ; B output_chunk ; INC LR1 1 ;;
 {% endif %}
last_chunk:
 ACTIVATE.QUANTIZE {{act_out0}} {{tail}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ;;
 INC LR3 {{stride}} ; ADD LR4 LR4 {{cr.pitch}} ;;
 {% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}} ;;{% endif %}
 BLT.S LR3 {{cr.width}}.H output_x ;;
 SUB LR4 LR4 {{cr.rewind}} ; ADD LR2 LR2 {{cr.coeff_step}}.L ;;
 ADD LR11 LR1 CR1 ;;
 BLT.S LR11 {{cr.output_rows}} output_channel ;;
 HALT ;;
