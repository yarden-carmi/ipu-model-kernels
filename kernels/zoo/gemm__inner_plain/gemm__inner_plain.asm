{% if false %}
    SET LR0 CR0 ; SET LR1 {{ cr.sixtyfour }} ; SET LR5 {{ cr.minusone }} ;;
    ADD LR1 LR1 {{ cr.sixtyfour }} ;;
    SET LR8 CR0 ; SET LR10 {{ cr.width }} ;;
narrow_block:
    SET LR2 LR8 ; SET LR4 CR0 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for block in range((k + 127) // 128) %}
    SET LR4 CR0 ; SET LR3 {{ cr.minusone }} ;;
    INC LR4 {{ block + 1 }} ; LD.MULT R0 LR4 {{ cr.w }} ;;
{% set count = [128, k - block * 128] | min %}
{% if count > 1 %}
    SET LR7 {{ cr.minusone }} ;;
    INC LR7 {{ count - 2 }} ;;
narrow_k_{{ block }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; ADD LR2 LR2 {{ cr.width }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 LR7 narrow_k_{{ block }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if not loop.last %} ; ADD LR2 LR2 {{ cr.width }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
    SET LR4 CR0 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.chunks }}.H {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.chunks }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.chunks }}.H {{ cr.tmp }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.tmp }} ; SET LR7 CR0 ;;
    SET LR4 CR0 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    INC LR4 {{ (k + 127) // 128 + 1 }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; SET LR3 {{ cr.minusone }} ; INC LR5 1 ;;
    {% if out0_d1 % 64 %}BEQ LR10 CR1 narrow_tail ;;{% endif %}
    INC LR7 63 ; B narrow_store ;;
{% if out0_d1 % 64 %}
narrow_tail:
    INC LR7 {{ out0_d1 % 64 - 1 }} ;;
{% endif %}
narrow_store:
    MULT.RC.VE LR1 LR3 0 LR0 {{ cr.full }}.L {{ cr.chunks }}.H ; ACC.ADD.FIRST ; INC LR3 1 ;;
    MULT.RC.VE LR1 LR6 0 LR0 {{ cr.full }}.L {{ cr.chunks }}.H ; ACC.ADD ; ADD LR6 LR3 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; BLT.S LR3 LR7 narrow_next ;;
    INC LR8 1 ; DEC LR10 1 ; BNE LR10 CR1 narrow_block ;;
    HALT ;;
narrow_next:
    INC LR5 1 ; B narrow_store ;;
{% elif false %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR3 CR0 ; SET LR10 {{ cr.rows }} ;;
direct_row:
    SET LR4 {{ cr.minusone }} ; SET LR6 CR0 ;;
    INC LR6 {{ (n + 127) // 128 }} ;;
direct_tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 {{ cr.k }} ;;
    SUB LR2 LR2 {{ cr.width }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.width }} ;;
direct_k:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.width }} ; BNE LR7 CR1 direct_k ;;
    DEC LR6 1 ; BEQ LR6 CR1 direct_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B direct_tile ;;
direct_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR3 1 ; DEC LR10 1 ;;
    BLT.S LR3 {{ cr.sixtyfour }} direct_continue ;;
    SET LR3 CR0 ; INC LR8 1 ;;
direct_continue:
    BNE LR10 CR0 direct_row ;;
    HALT ;;
{% elif n == 1 %}
{% macro dot_tile(count, label, ds) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ count - 1 }} ;;
{{ label }}_channel:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR8 ; INC LR4 1 ; SET LR3 {{ cr.dot_chunks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; DEC LR3 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
{% if k > 128 %}
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128 - 1) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
{% endfor %}
{% else %}
{{ label }}_chunk:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR2 1 ; INC LR4 1 ; DEC LR3 1 ; LD.MULT R0 LR4 {{ cr.w }} ; BNE LR3 CR1 {{ label }}_chunk ;;
{% endif %}
{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
    INC LR7 1 ; INC LR6 1 ; BLT.S LR7 LR11 {{ label }}_channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
dot_row:
    SET LR4 {{ cr.minusone }} ;;
{% if n // 128 %}
    SET LR9 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ n // 128 - 1 }} ;;
dot_tile_loop:
    {{ dot_tile(128, 'full', cr.full) }}
    INC LR9 1 ; BLT.S LR9 LR12 dot_tile_loop ;;
{% endif %}
{% if n % 128 %}
    {{ dot_tile(n % 128, 'tail', cr.tail) }}
{% endif %}
    ADD LR8 LR8 {{ cr.width }} ; DEC LR10 1 ; BNE LR10 CR1 dot_row ;;
    HALT ;;
{% else %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 CR0 ;;
    INC LR6 {{ (n + 127) // 128 }} ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR7 {{ cr.chunks }}.L ;;
{% if k >= 128 %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
{% for group in range(4) %}
{% for i in range(32) %}
    {{ mac() }}{% if group == 3 and i == 29 %} ; DEC LR7 1{% elif group == 3 and i == 30 %} ; INC LR2 1{% elif group == 3 and i == 31 %} ; BNE LR7 CR0 chunk{% endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% if k % 128 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
{% for i in range((k % 128 + 31) // 32) %}
{% for j in range([32, k % 128 - i * 32] | min) %}
    {{ mac() }} ;;
{% endfor %}
{% endfor %}
{% endif %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR8 LR8 {{ cr.width }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
{% endif %}
