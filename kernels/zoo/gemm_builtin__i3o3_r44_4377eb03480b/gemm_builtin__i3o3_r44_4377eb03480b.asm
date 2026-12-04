{% if k <= 32 %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 {% if k == 1 %}; DEC LR5 1{% endif %} ; SET LR9 {{ cr.n }} ;;
channel_fast:
    SET LR6 CR0 ; SET LR7 {{ cr.tiles }} ;;
{% if k > 1 %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR10 CR0 ;;
{% endif %}
tile_fast:
{% if k > 1 %}
    LD.MULT R0 LR5 {{ cr.coeff }} ; SET LR2 LR6 ; SET LR8 LR5 ; SET LR11 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ; INC LR11 127 ; DEC LR10 1 ;;
{% else %}
    SUB LR2 LR6 {{ cr.tiles }} ; SET LR10 CR0 ; SET LR8 LR5 ;;
    LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ; SET LR11 CR0 ; DEC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ; INC LR11 127 ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
{% if k == 1 %}
    LD.MULT R1 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
{% endif %}
{% for i in range(k) %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 {% if loop.first and k > 1 %}; LD.MULT R1 LR8 {{ cr.coeff }} ; INC LR8 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 {% if not loop.last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }}{% elif k > 1 %}; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if k == 1 %}; INC LR6 1{% else %}; SET LR10 CR0{% endif %}; DEC LR7 1 ; BLT.S CR1 LR7 tile_fast ;;
{% if k > 1 %}
    SET LR5 LR8 ; DEC LR9 1 ;;
    INC LR5 1 ; BNE LR9 CR0 channel_fast ;;
{% else %}
    SET LR5 LR8 ; DEC LR9 1 ;;
    BNE LR9 CR0 channel_fast ;;
{% endif %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 ; DEC LR5 1 ; SET LR9 {{ cr.n }} ;;
channel_packed:
    SET LR6 CR0 ; SET LR7 {{ cr.tiles }} ;;
tile_packed:
    SUB LR2 LR6 {{ cr.tiles }} ; SET LR8 LR5 ;;
    LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for chunk in range((k + 127) // 128) %}
    LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    LD.MULT R1 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR4 CR0 ;;
    INC LR11 127 ; DEC LR10 1 ; INC LR4 {{ [128, k - chunk * 128] | min - 1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
reduce_packed_{{ chunk }}:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; BLT.S LR10 LR4 next_packed_{{ chunk }} ;;
    B end_packed_{{ chunk }} ;;
next_packed_{{ chunk }}:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ; B reduce_packed_{{ chunk }} ;;
end_packed_{{ chunk }}:
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 tile_packed ;;
    SET LR5 LR8 ; DEC LR9 1 ;;
    BNE LR9 CR0 channel_packed ;;
    HALT ;;
{% if false %}
{% macro loadcoef() %}LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR9 {{ cr.n }} ; DEC LR3 1 ;;
channel:
    SET LR6 CR0 ; SET LR7 {{ cr.tiles }} ;;
tile:
    SET LR8 LR5 ; SUB LR2 LR6 {{ cr.tiles }} ; SET LR4 {{ cr.k }} ;;
    DEC LR8 1 ;;
    {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
    {{ loadcoef() }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not loop.last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }}{% endif %} ;;
{% if not loop.last %}    {{ loadcoef() }} ;;
{% endif %}
{% endfor %}
{% else %}
reduce:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR4 1 ;;
    BEQ LR4 CR0 finish ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
    {{ loadcoef() }} ; B reduce ;;
finish:
{% endif %}
{% if false %}
    BEQ LR7 CR1 last_tile ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 tile ;;
{% if false %}
    B channel_end ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
channel_end:
{% endif %}
    SET LR5 LR8 ; DEC LR9 1 ;;
    INC LR5 1 ; BNE LR9 CR0 channel ;;
    HALT ;;
{% endif %}
{% endif %}
