{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set groups = (in0_d2 + 127) // 128 %}
{% set edge = in0_d1 % 128 %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro shifted_exp(row) %}
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 {{ row }} {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'exp2') }}{% if row == 'LR3' %} ; INC LR4 1{% endif %} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro bias_load(col_row, lane, acc, extra='') %}
{% if s1_broadcast == 'row' %}
    # The handed bias has one value in lane zero of each physical row.
    LD.MULT R0 {{ col_row }} {{ cr.in2 }} ;;
    MULT.RC.VE LR15 LR0 0 LR0 {{ d }} {{ iq }} ; {{ acc }} {{ extra }} ;;
{% else %}
    LD.MULT R0 {{ col_row }} {{ cr.in2 }} ;;
    MULT.RC.VE LR15 {{ lane }} 0 LR0 {{ d }} {{ iq }} ; {{ acc }} {{ extra }} ;;
{% endif %}
{% endmacro %}
{% macro reduce(tag, acc) %}
    SET LR3 CR0 ;;
    LD.MULT R0 LR3 {{ cr.work }} ;;
    BEQ LR6 CR0 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; {{ acc }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ; BLT.S LR3 LR4 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; {{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; SET LR13 CR0 ;;
    ADD LR15 LR14 LR14 ;;
    ADD LR6 LR5 CR1 ; ADD LR2 LR12 LR11 ; SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
{{ vec('LR2',cr.coeff,'CR1','ACC.ADD.FIRST',q,save('LR6',iq)) }}
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR15 ;;
tile:
    # The appended row is always eligible for the maximum.
    SET LR4 CR0 ; SET LR6 LR11 ;;
    {{ bias_load('LR6','LR4','ACC.ADD.FIRST','; LD.MULT R0 LR1 ' ~ cr.coeff) }}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR11') }} ; SET LR3 CR0 ; SET LR2 LR1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.work }} LR14 ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR4 LR11 ;;
prepare:
    # Invert the Boolean fill mask. A padded lane has no mask.
    INC LR4 1 ; BGE.S LR1 LR10 all_bin ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR4',q,'relu') }} ;;
    # Gather the current reduction lane directly from column-major input rows.
    MULT.RC.VE LR15 CR0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; SET LR4 CR0 ; SET LR7 CR0 ; ADD LR6 LR1 CR1 ;;
{% if edge %}
    BGE.S LR6 LR10 gather_edge ;;
{% endif %}
    INC LR4 125 ;{% if edge %} B gather_start ;{% endif %};
{% if edge %}
gather_edge:
{% if edge < 3 %}
    DEC LR4 {{ 3 - edge }} ;;
{% elif edge > 3 %}
    INC LR4 {{ edge - 3 }} ;;
{% endif %}
{% endif %}
gather_start:
    ADD LR6 LR13 LR9 ; DEC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    BLT.S LR4 LR7 gather_last ;;
gather:
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.log2e }}.H ; INC LR7 1 ; INC LR6 {{ groups }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR7 LR4 gather ;;
gather_last:
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.log2e }}.H ; INC LR7 1 ; ADD LR4 LR11 LR3 ;;
    INC LR4 1 ; B bias ;;
all_bin:
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST {{ save('LR4') }} ;;
    MULT.RC.VE LR15 CR0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
bias:
    {{ bias_load('LR3','LR8','ACC.ADD') }}
    ADD LR6 LR1 CR1 ;;
    BLT.S LR6 LR12 no_bin ;;
    # The bin column is either alone or occupies the input tile's first padded lane.
    ADD LR6 LR12 LR3 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
no_bin:
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; LD.MULT R0 LR4 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3') }} ; INC.MODP2 LR8 CR1 7 ; ADD LR2 LR2 LR10 ;;
    INC LR3 1 ;;
    BNZ LR8 next_row ;;
    INC LR9 1 ;;
next_row:
    BLT.S LR3 LR11 prepare ;;

    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    SUB LR6 LR11 CR1 ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('max','ACC.MAX') }}
    # Keep the maximum above the log ramp workspace even for short reductions.
    SUB LR4 LR5 CR1 ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR4 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR14 ;;
    SET LR4 LR11 ;;
exp_loop:
{{ shifted_exp('LR3') }}
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
    INC LR3 1 ;;
    BLT.S LR3 LR11 exp_loop ;;
{{ shifted_exp('LR11') }}
{{ vec('LR5',cr.work,'CR1','ACC.ADD.FIRST') }}
    SUB LR4 LR6 CR1 ;;
{{ reduce('sum','ACC.ADD') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; ADD LR9 LR12 LR11 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR9 1 ; INC LR6 24 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
spline:
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'relu') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR5') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ; INC LR9 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR6 spline ;;
    SUB LR4 LR5 CR1 ; LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    DEC LR6 1 ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('log_sum','ACC.SUB') }}
    ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
{% for group in range(groups) %}
    INC LR13 128 ;{% if loop.last %} INC LR1 1 ; B tile ;{% endif %};
{% endfor %}
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;
