{% set chunks = (cin + 127) // 128 %}
{% set op = 2 if out0_d3 <= 64 and out0_d2 % 2 == 0 else 1 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro bias_init() %}
 LD.MULT R0 LR1 {{cr.weights}} ; ADD LR6 LR1 CR1 ;;
 MULT.EE LR14 CR1 0 LR14 {{full}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.weights}} ;;
 MULT.EE LR14 CR1 0 LR14 {{full}} {{q}} ; ACC.ADD ;;
{% endmacro %}
{% macro tap(tag) %}
 BLT.S LR9 CR0 skip_{{tag}} ;;
 BGE.S LR9 {{cr.input_dims}}.H skip_{{tag}} ;;
 SET LR11 LR7 ; SET LR12 CR0 ;;
chunk_{{tag}}:
 LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ; DEC LR6 1 ;;
 LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
 MULT.RC.VV LR14 R0 0 LR14 {{full}} {{q}} ; AGG.SUM LR4 {{full}} ; LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
 MULT.RC.VV LR14 R0 0 LR14 {{full}} {{q}} ; AGG.SUM LR4 {{full}} ; INC LR6 1 ; INC LR11 1 ; INC LR12 1 ; BLT.S LR12 {{cr.chunks}}.L chunk_{{tag}} ;;
 B next_{{tag}} ;;
skip_{{tag}}:
 ADD LR6 LR6 {{cr.chunks}}.H ;;
next_{{tag}}:
 INC LR9 1 ; INC LR7 {{chunks}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
channel:
 SET LR2 CR0 ; SET LR5 CR0 ; SET LR4 CR0 ;;
 SET LR15 CR0 ; SET LR13 CR0 ;;
 {{bias_init()}}
row:
 SET LR3 CR0 ;;
pixel:
 ADD LR6 LR1 CR1 ; SET LR7 LR5 ; SET LR8 LR2 ;;
 INC LR6 1 ;;
 {% if padding %}SUB LR7 LR7 {{cr.offsets}}.L ; DEC LR8 {{padding}} ;;{% endif %}
ky:
 SET LR9 LR3 ; BLT.S LR8 CR0 skip_y ;;
 {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
 BGE.S LR8 {{cr.input_dims}}.L skip_y ;;
 {% for x in range(kw) %}{{tap(x)}}{% endfor %}
 B next_y ;;
skip_y:
 {% for x in range(kw) %}ADD LR6 LR6 {{cr.chunks}}.H ;;{% endfor %}
 {% for n in range(0, kw*chunks, 255) %}INC LR7 {{[255,kw*chunks-n]|min}} ;;{% endfor %}
next_y:
 ADD LR7 LR7 {{cr.offsets}}.H ; INC LR8 1 ; SET LR10 LR2 ;;
 INC LR10 {{kh-padding}} ;;
 BLT.S LR8 LR10 ky ;;
 INC LR4 1 ; INC LR3 {{stride}} ; INC LR5 {{stride*chunks}} ;;
 BNE LR4 {{cr.full}}.H no_full ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR0 ; SET LR4 CR0 ;;
 INC LR0 1 ;;
 {{bias_init()}}
no_full:
 BLT.S LR3 {{cr.output_dims}}.H pixel ;;
 ADD LR5 LR5 {{cr.row_step}} ; INC LR2 {{stride}} ; INC LR15 1 ;;
 {% if op == 2 %}
 INC LR13 1 ;;
 BLT.S LR13 {{cr.pair}}.L flushed ;;
 SET LR13 CR0 ;;
 {% endif %}
 BEQ LR4 CR0 flushed ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR0 ;;
 INC LR0 1 ; SET LR4 CR0 ;;
 {{bias_init()}}
flushed:
 BLT.S LR15 {{cr.output_dims}}.L row ;;
 ADD LR1 LR1 {{cr.weightstep}}.L ;;
 BLT.S LR1 {{cr.weightstep}}.H channel ;;
 HALT ;;
