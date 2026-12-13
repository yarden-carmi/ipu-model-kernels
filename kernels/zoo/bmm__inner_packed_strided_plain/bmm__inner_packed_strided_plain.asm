{% if m == 1 and k <= 128 and in0_d3 <= 32 and in0_d4 * 32 <= 128 and k == in0_d3 * in0_d4 and b <= 32 and b == out0_d1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 {{ cr.tail }} ;;
column_packed:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR8 LR2 ;;
    DEC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
{% macro packed_dot(last) %}
{% if not last %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.ktail }}.L ; INC LR6 1 ; ADD LR4 LR4 LR12 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    ADD LR8 LR8 LR11 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.ktail }}.L ; INC LR6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
{% endmacro %}
{% for i in range(b) %}
    {{ packed_dot(loop.last) }}
{% endfor %}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR14 column_packed ;;
    HALT ;;
{% elif m == 1 and n <= 64 and k <= 4096 and in1_d0 == 1 and in1_d1 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
col_simple:
    SUB LR3 LR2 {{ cr.n }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
{% for c in range((k + 127) // 128) %}
{% set count = [128, k - c*128] | min %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR6 CR0 ;;
{% if count > 1 %}    DEC LR6 1 ;;{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.n }} ;;
{% if count > 1 %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c == 0 else '' }} LR2 {{ cr.ktail }}.H ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.n }} ; INC LR6 1 ; SET LR7 CR0 ;;
{% if count > 2 %}
    INC LR7 {{ count - 2 }} ;;
simple_{{ c }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.ktail }}.H ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.n }} ; INC LR6 1 ; DEC LR7 1 ; BNE LR7 CR1 simple_{{ c }} ;;
{% endif %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.ktail }}.H ; INC LR6 1 ;;
{% else %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c == 0 else '' }} LR2 {{ cr.ktail }}.H ;;
{% endif %}
{% endfor %}
    INC LR2 1 ; BLT.S LR2 {{ cr.tail }} col_simple ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% elif k == 512 and n == 64 and m == 512 and in0_d1 == 4 and in1_d1 == 4 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR4 CR0 ;;
batch_scalar:
    SET LR5 LR13 ;;
pair_scalar:
    SET LR6 CR0 ;;
column_scalar:
    SET LR7 LR6 ; SET LR10 LR2 ; ADD LR9 LR2 {{ cr.achunks }} ;;
{% for c in range(4) %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ;;
    LD.MULT R1 LR9 {{ cr.in0 }} ; INC LR9 1 ;;
    SET LR8 CR0 ; SET LR12 {{ cr.achunks }} ;;
    SET LR12 CR0 ; INC LR12 128 ; SET LR11 LR6 ;;
    INC LR11 64 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.n }} ;;
    MULT.RC.VE LR4 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c == 0 else '' }} LR6 {{ cr.ktail }}.H ;;
    MULT.RC.VE LR4 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c == 0 else '' }} LR11 {{ cr.ktail }}.H ; INC LR8 1 ; INC LR12 1 ;;
scalar_k_{{ c }}:
    MULT.RC.VE LR4 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.ktail }}.H ;;
    MULT.RC.VE LR4 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.ktail }}.H ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.n }} ; INC LR8 1 ; INC LR12 1 ; BLT.S LR8 {{ cr.lanes }} scalar_k_{{ c }} ;;
{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.tail }} column_scalar ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR2 LR9 CR0 ; DEC LR5 2 ;;
    BNE LR5 CR0 pair_scalar ;;
    INC LR4 1 ; DEC LR3 1 ; BNE LR3 CR1 batch_scalar ;;
    HALT ;;
{% else %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR11 {{ cr.groups }} ; SET LR9 CR0 ;;
batch:
    SET LR10 LR13 ;;
row:
    SET LR1 CR0 ;;
tile:
    SET LR5 CR0 ;;
column:
    SET LR6 LR3 ; SET LR7 LR4 ; SET LR8 {{ cr.achunks }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.RC.VV LR9 R0 0 LR9 {% if k <= 128 %}{{ cr.ktail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {% if k <= 128 %}{{ cr.ktail }}{% else %}{{ cr.full }}{% endif %}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
{% if k > 128 %}
    BEQ LR8 CR0 chunks_done ;;
chunks:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    BEQ LR8 CR1 last_chunk ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ; B chunks ;;
last_chunk:
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.ktail }}.L ;;
{% endif %}
chunks_done:
    INC LR5 1 ; INC LR1 1 ; ADD LR4 LR4 {{ cr.achunks }} ;;
    BEQ LR1 {{ cr.n }} store_tail ;;
    BLT.S LR5 {{ cr.lanes }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR3 {{ cr.achunks }} ; DEC LR10 1 ;;
    INC LR2 1 ; SUB LR4 LR4 {{ cr.bbatch }} ; BNE LR10 CR0 row ;;
    ADD LR4 LR4 {{ cr.bbatch }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;
{% endif %}
