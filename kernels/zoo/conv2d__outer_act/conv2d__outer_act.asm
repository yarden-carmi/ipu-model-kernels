{% set chunks = (cin + 127) // 128 %}
{% macro change(reg, amount) %}
{% if amount > 0 %}{% for i in range(amount // 255) %}INC {{ reg }} 255 ;;{% endfor %}{% if amount % 255 %}INC {{ reg }} {{ amount % 255 }} ;;{% endif %}
{% elif amount < 0 %}{% for i in range((-amount) // 255) %}DEC {{ reg }} 255 ;;{% endfor %}{% if (-amount) % 255 %}DEC {{ reg }} {{ (-amount) % 255 }} ;;{% endif %}{% endif %}
{% endmacro %}

{% macro kernel_row(ky) %}
 SET LR10 LR12 ; SET LR4 LR3 ; SET LR8 LR15 ;;
 {{ change('LR10', ky - padding) }}
 BLT.S LR10 CR0 skip_row_{{ ky }} ;;
 BGE.S LR10 {{ cr.in0_d2 }} skip_row_{{ ky }} ;;
 {{ change('LR4', ((ky - padding) * in0_d3 - padding) * chunks) }}
 {{ change('LR8', -padding) }}
 {% for kx in range(kw) %}
 BLT.S LR8 CR0 skip_pixel_{{ ky }}_{{ kx }} ;;
 BGE.S LR8 {{ cr.in0_d3 }} skip_pixel_{{ ky }}_{{ kx }} ;;
 {% if chunks > 1 %}
 SET LR10 LR4 ;;
 {{ change('LR10', chunks - 1) }}
 chunk_{{ ky }}_{{ kx }}:
 {% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR5 {{ cr.weights }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; INC LR4 1 ; INC LR5 1 {% if chunks > 1 %}; BLT.S LR4 LR10 chunk_{{ ky }}_{{ kx }}{% endif %} ;;
 B next_pixel_{{ ky }}_{{ kx }} ;;
 skip_pixel_{{ ky }}_{{ kx }}:
 {{ change('LR4', chunks) }}
 {{ change('LR5', 2 * chunks) }}
 next_pixel_{{ ky }}_{{ kx }}:
 {% if not loop.last %}INC LR8 1 ;;{% endif %}
 {% endfor %}
 B end_row_{{ ky }} ;;
 skip_row_{{ ky }}:
 {{ change('LR5', kw * chunks * 2) }}
 end_row_{{ ky }}:
{% endmacro %}

 SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 SET LR9 CR0 ; SET LR14 CR0 ;;
 channel:
 SET LR2 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 row:
 SET LR1 CR0 ; SET LR15 CR0 ; SET LR3 LR13 ;;
 LD.MULT.CYCLIC LR14 {{ cr.biases }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR14 {{ cr.biases }} LR0 ; INC LR14 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR14 1 ;;
 pixel:
 SET LR5 LR6 ;;
 {% for ky in range(kh) %}{{ kernel_row(ky) }}{% endfor %}
 {{ change('LR3', stride * chunks) }}
 {{ change('LR15', stride) }}
 INC LR1 1 ; BLT.S LR1 {{ cr.out_x_end }} pixel ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
 INC LR7 1 ;;
 {{ change('LR13', stride * in0_d3 * chunks) }}
 {{ change('LR12', stride) }}
 INC LR2 1 ; BLT.S LR2 {{ cr.out_y_end }} row ;;
 ADD LR6 LR6 {{ cr.channel_weights }} ; INC LR14 2 ; INC LR9 1 ;;
 BLT.S LR9 {{ cr.cout }} channel ;;
 HALT ;;
