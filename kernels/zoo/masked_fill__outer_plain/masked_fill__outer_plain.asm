{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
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
    INC LR14 128 ; ADD LR5 LR11 LR11 ; SET LR7 CR0 ;;
    ADD LR15 LR14 LR14 ; INC LR5 2 ;;
    ADD LR6 LR5 CR1 ; ADD LR2 LR12 LR11 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.coeff }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
{{ vec('LR2',cr.coeff,'CR1','ACC.ADD.FIRST',q,save('LR6',iq)) }}
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR15 ;;
tile:
    # The appended row is always eligible for the maximum.
    SET LR4 CR0 ; SET LR6 LR10 ;;
    INC.MODP2 LR4 LR11 7 ;;
    BZ LR4 appended_bias ;;
    DEC LR6 1 ;;
appended_bias:
    LD.MULT R0 LR6 {{ cr.in2 }} ;;
    MULT.RC.VE LR15 LR4 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR11') }} ; SET LR3 CR0 ; SET LR2 LR1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.work }} LR14 ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR4 LR11 ;;
prepare:
    # Invert the Boolean fill mask. A padded lane has no mask.
    INC LR4 1 ; BGT.S LR7 LR13 all_bin ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR4',q,'relu') }} ;;
    # Gather just this logical row from the column-major input. Each
    # column advances by one full run of reduction chunks.
    MULT.RC.VE LR15 CR0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; ADD LR6 LR7 LR9 ; SUB LR5 LR0 CR1 ; SET LR4 LR10 ;;
{% for i in range(7) %}
    ADD LR4 LR4 LR4 ;;
{% endfor %}
    SUB LR4 LR4 LR10 ;;
    ADD LR4 LR4 LR7 ;;
    BLE.S LR4 LR13 gather_limit ;;
    SET LR4 LR13 ;;
gather_limit:
    ADD LR4 LR4 LR9 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    SUB LR4 LR4 LR10 ;;
    BGT.S LR6 LR4 gathered ;;
gather:
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.gather_ds }}.L ; INC LR5 1 ; ADD LR6 LR6 LR10 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR6 LR4 gather ;;
gathered:
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.gather_ds }}.L ; INC LR5 1 ; ADD LR4 LR3 LR11 ;;
    ADD LR5 LR11 LR11 ; INC LR4 1 ;;
    INC LR5 2 ; B bias ;;
all_bin:
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST {{ save('LR4') }} ;;
    MULT.RC.VE LR15 CR0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ;;
bias:
    LD.MULT R0 LR9 {{ cr.in2 }} ;;
    MULT.RC.VE LR15 LR8 0 LR0 {{ d }} {{ iq }} ; ACC.ADD ;;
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
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3') }} ; INC.MODP2 LR8 CR1 7 ; ADD LR2 LR2 {{ cr.gather_ds }}.H ;;
    INC LR3 1 ;;
    BNZ LR8 next_row ;;
    INC LR9 1 ;;
next_row:
    BLT.S LR3 LR11 prepare ;;

    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    SUB LR6 LR11 CR1 ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('max','ACC.MAX') }}
    SUB LR4 LR5 CR1 ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR4 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR14 ;;
    SET LR4 LR11 ;;
exp_loop:
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'exp2') }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
    INC LR3 1 ;;
    BLT.S LR3 LR11 exp_loop ;;
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR11 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'exp2') }} ;;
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
    # Advance the base by 128 column runs, not by a padded tensor copy.
    SET LR6 LR10 ;;
{% for i in range(7) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
    ADD LR7 LR7 LR6 ; INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;
