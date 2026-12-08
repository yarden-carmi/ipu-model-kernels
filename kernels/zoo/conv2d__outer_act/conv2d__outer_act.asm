{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.store_masks ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% macro mac(first=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM{{ '.FIRST' if first else '' }} LR12 {{ full }}
{% endmacro %}
{% macro clear() %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
{% endmacro %}
{% macro store(mask=full) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR12 CR0 ; {{ clear() }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR14 CR0 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
    {{ clear() }} ;;
channel:
    SET LR2 CR0 ; SET LR3 {{ cr.origin }} ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
group:
    SET LR13 CR0 ; ADD LR14 LR14 {{ cr.packing }}.H ;;
out_y:
    SET LR4 CR0 ; SET LR5 LR3 ;;
{% if padding %}    DEC LR4 {{ padding }} ;;{% endif %}
out_x:
    SET LR10 LR11 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 ; SET LR6 LR2 ; SET LR7 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR12 {{ full }} ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR10 1 ;;
ky:
    BLT.S LR6 CR0 skip_y ;;
    BGE.S LR6 {{ cr.input_hw }}.H skip_y ;;
    SET LR8 LR4 ; SET LR9 LR7 ;;
kx:
    BLT.S LR8 CR0 skip_x ;;
    BGE.S LR8 {{ cr.input_hw }}.L skip_x ;;
{% for b in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 ;;
    {{ mac() }} ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.weights }} LR0 ;;
    {{ mac() }} ; INC LR10 1 ; INC LR9 1 ;;
{% endfor %}
end_x:
    SET LR15 LR4 ; INC LR8 1 ;;
    INC LR15 {{ kw }} ;;
    BLT.S LR8 LR15 kx ;;
end_y:
    SET LR15 LR2 ; INC LR6 1 ; ADD LR7 LR7 {{ cr.pitch }} ;;
    INC LR15 {{ kh }} ;;
    BLT.S LR6 LR15 ky ;;
    INC LR12 1 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR12 LR15 next_pixel ;;
    {{ store() }}
next_pixel:
    INC LR4 {{ stride }} ; INC LR5 {{ stride * ib }} ;;
    BLT.S LR4 {{ cr.ends }}.L out_x ;;
    INC LR2 {{ stride }} ; ADD LR3 LR3 {{ cr.y_step }} ; INC LR13 1 ;;
    BGE.S LR2 {{ cr.ends }}.H flush_group ;;
    BLT.S LR13 {{ cr.packing }}.L out_y ;;
flush_group:
    BGE.S LR1 LR14 group_done ;;
    BEQ LR12 CR0 zero_row ;;
    BGE.S LR2 {{ cr.ends }}.H final_tail ;;
    {{ store(cr.tails ~ '.L') }}
    B flush_group ;;
final_tail:
    {{ store(cr.tails ~ '.H') }}
    B flush_group ;;
zero_row:
    {{ store(cr.store_masks ~ '.H') }}
    B flush_group ;;
group_done:
    BLT.S LR2 {{ cr.ends }}.H group ;;
{% set channel_rows = 2 * (1 + kh * kw * ib) %}
{% for start in range(0, channel_rows, 255) %}
    INC LR11 {{ [255, channel_rows - start] | min }} ;;
{% endfor %}
    BLT.S LR11 {{ cr.weight_rows }} channel ;;
    HALT ;;
skip_x:
    INC LR9 {{ ib }} ; INC LR10 {{ 2 * ib }} ; B end_x ;;
skip_y:
    INC LR10 {{ 2 * ib * kw }} ; B end_y ;;
