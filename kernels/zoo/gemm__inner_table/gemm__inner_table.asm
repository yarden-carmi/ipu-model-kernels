{% set f = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% set iq = cr.gemm_qf ~ '.L' %}
{% set cq = cr.gemm_qf ~ '.H' %}
{% set q = cr.work_qf ~ '.L' %}
{% set sq = q %}
{% set chunks = (s0_k + 127) // 128 %}
{% set tiles = (s0_m + 127) // 128 %}
{% set n = s0_n %}
{% macro number(r, value) %}
    SET {{r}} CR0 ;;
    {% for bit in range(value.bit_length()-1, -1, -1) %}
        {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% if (value // 2**bit) % 2 %} INC {{r}} 1 ;;{% endif %}
        {% else %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro lut(base) %}
    SET LR1 CR0 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{base}} LR1{% if i %} ; INC LR1 1{% endif %} ;;{% endfor %}
{% endmacro %}
{% macro vector(op, fmt=q, scalar='CR1') -%}
    MULT.VE LR0 {{scalar}} 0 LR0 {{f}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro product(op, slot='LR0', src='R0', fmt=q) -%}
    MULT.RC.VV {{slot}} {{src}} 0 LR0 {{f}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro save(ptr, parts=2, fn='identity') %}
    ACTIVATE.QUANTIZE {{fn}} {{f}} {{q}} {{cr.tmp}} {{ptr}} ;;
    {% for i in range(parts - 1) %}
        LD.MULT R0 {{ptr}} {{cr.tmp}} ;;
        {{vector('SUB')}} ; INC {{ptr}} 1 ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} {{ptr}} ;;
    {% endfor %}
{% endmacro %}
{% macro at(ptr, addr) %}
    SET {{ptr}} CR0 ;; {% if addr %}INC {{ptr}} {{addr}} ;;{% endif %}
{% endmacro %}
{# Reduce the handed K-lane rows into consecutive token lanes. #}
    {{lut(cr.lut)}}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {{number('LR12', n)}}
    {{number('LR13', tiles)}}
    {{number('LR2',128)}}
    DEC LR15 1 ;;
gemm_tile:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    {{at('LR3',40)}}
    SET LR8 LR2 ;;
    BNE LR13 CR1 gemm_channel ;;
    {{at('LR8',(s0_m-1)%128+1)}}
gemm_channel:
    SET LR9 LR4 ; SET LR1 LR3 ;;
    {% for i in range(3) %}
    LD.MULT R0 LR1 {{cr.aux}} ;;
    MULT.EE LR14 CR1 0 LR0 {{f}} {{q}} ; ACC.{{'ADD.FIRST' if loop.first else 'ADD'}} ; INC LR1 1 ;;
    {% endfor %}
    SET LR10 CR0 ;;
{% if chunks <= 12 %}
    {# Keep both digits of the first K panel resident across all tokens. #}
    ADD LR11 LR2 LR2 ; SET LR1 LR6 ; LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{cr.w}} LR2 ;;
gemm_pixel:
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR1 LR6 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{iq}} ; AGG.SUM LR10 {{f}} ; INC LR1 2 ; INC LR9 1 ;;
    MULT.RC.VV LR2 R0 0 LR0 {{f}} {{iq}} ; AGG.SUM LR10 {{f}}{% if chunks > 1 %} ; LD.MULT R0 LR9 {{cr.in0}}{% endif %} ;;
    {% for j in range(1,chunks) %}
    LD.MULT.CYCLIC LR1 {{cr.w}} LR11 ; INC LR9 1 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{f}} {{iq}} ; AGG.SUM LR10 {{f}} ; LD.MULT.CYCLIC LR1 {{cr.w}} LR11 ; INC LR1 1 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{f}} {{iq}} ; AGG.SUM LR10 {{f}} ; INC LR1 1{% if not loop.last %} ; LD.MULT R0 LR9 {{cr.in0}}{% endif %} ;;
    {% endfor %}
    INC LR10 1 ;;
    BLT.S LR10 LR8 gemm_pixel ;;
    SET LR6 LR1 ;;
{% else %}
gemm_pixel:
    SET LR11 LR6 ; SET LR1 CR0 ; LD.MULT R0 LR9 {{cr.in0}} ;;
gemm_chunk:
    LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{iq}} ; AGG.SUM LR10 {{f}} ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR1 1 ; BEQ LR1 LR15 gemm_last_chunk ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{iq}} ; AGG.SUM LR10 {{f}} ; INC LR11 1 ; LD.MULT R0 LR9 {{cr.in0}} ; B gemm_chunk ;;
gemm_last_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{iq}} ; AGG.SUM LR10 {{f}} ; INC LR11 1 ;;
    INC LR10 1 ;;
    BLT.S LR10 LR8 gemm_pixel ;;
    SET LR6 LR11 ;;
{% endif %}
    {{at('LR1',64)}} {{save('LR1',3)}}
    {% macro restore(start, op='ADD.FIRST', next='ADD') %}
        {{at('LR1',start)}}
        {% for i in range(3) %}
        LD.MULT R0 LR1 {{cr.tmp}} ;;
        {{vector(op if loop.first else next)}} ; INC LR1 1 ;;
        {% endfor %}
    {% endmacro %}
    {{restore(64)}}
    {{vector('MAX',scalar='CR0')}} ;;
    {{at('LR1',67)}} {{save('LR1',3)}}
    {{restore(64)}}
    {{at('LR1',2)}}
    LD.MULT.CYCLIC LR1 {{cr.aux}} LR0 ;;
    {{at('LR1',67)}}
    {% for i in range(3) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{product('SUB')}} ; INC LR1 1 ;;
    {% endfor %}
    LD.MULT R0 LR0 {{cr.aux}} ;;
    {{vector('MAX')}} ;;
    {{at('LR1',6)}}
    SET LR9 CR0 ;;
    LD.MULT R0 LR1 {{cr.aux}} ;;
    {{vector('ADD')}} ; ACTIVATE.QUANTIZE generic {{f}} {{cq}} {{cr.tmp}} LR9 ;;
    {{at('LR1',39)}}
    LD.MULT R0 LR1 {{cr.aux}} ;;
    {{at('LR10',30)}}
gelu_sample:
    {{vector('ADD')}} ; INC LR9 1 ; ACTIVATE.QUANTIZE generic {{f}} {{cq}} {{cr.tmp}} LR9 ; BLT.S LR9 LR10 gelu_sample ;;
    {{at('LR1',38)}}
    LD.MULT.CYCLIC LR1 {{cr.aux}} LR0 ;;
    SET LR9 CR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{product('ADD.FIRST',fmt=cq)}} ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
gelu_sum:
    {{product('ADD',fmt=cq)}} ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ; BLT.S LR9 LR10 gelu_sum ;;
    {{product('ADD',fmt=cq)}} ;;
    {{restore(67,'ADD')}}
    ACTIVATE.QUANTIZE identity {{f}} {{sq}} {{cr.s0}} LR5 ;;
    LD.MULT R0 LR5 {{cr.s0}} ; ADD LR1 LR5 LR5 ;;
    {{vector('SUB')}} ; ACTIVATE.QUANTIZE identity {{f}} {{sq}} {{cr.s0lo}} LR1 ;;
    LD.MULT R0 LR1 {{cr.s0lo}} ;;
    {{vector('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{f}} {{sq}} {{cr.s0lo}} LR1 ;;
gelu_next:
    INC.MODP2 LR14 CR1 7 ; INC LR5 1 ; INC LR7 1 ;;
    BNE LR14 CR0 gelu_same_group ;;
    INC LR3 9 ;;
gelu_same_group:
    BLT.S LR7 LR12 gemm_channel ;;
    {{number('LR1', chunks * 128)}}
    ADD LR4 LR4 LR1 ;;
    DEC LR13 1 ; BNE LR13 CR1 gemm_tile ;;

{# Fixed scratch rows: sum 0:3, mean 18:21, variance 5:7, seed 7:9,
   seed squared 9:11, variance times seed squared 11:13, normalized 13:15.
   Centered rows are interleaved triples starting at 32. #}
{% macro average() %}
    SET LR1 CR0 ;;
    {{save('LR1',3)}}
    {% for i in range(3) %}
    {{at('LR1', i+3)}}
    LD.MULT.CYCLIC LR1 {{cr.aux}} LR0 ;;
    SET LR1 CR0 ;;
    {% for j in range(3) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{product('ADD.FIRST' if i == 0 and j == 0 else 'ADD')}} ; INC LR1 1 ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro pair_product(a,b,slot0='LR0',slot1='LR2') %}
    {{at('LR1',a)}}
    LD.MULT.CYCLIC LR1 {{cr.tmp}} {{slot0}} ;;
    LD.MULT.CYCLIC LR1 {{cr.tmp}} {{slot1}} ; INC LR1 1 ;;
    {{at('LR1',b)}}
    {% for i in range(2) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{product('ADD.FIRST' if loop.first else 'ADD',slot0)}} ;;
    {{product('ADD',slot1)}} ; INC LR1 1 ;;
    {% endfor %}
{% endmacro %}
{% macro refine() %}
    {{pair_product(7,7)}}
    {{at('LR1',9)}} {{save('LR1')}}
    {{pair_product(5,9)}}
    {{at('LR1',11)}} {{save('LR1')}}
    {{pair_product(7,11)}}
    {{at('LR1',15)}} {{save('LR1')}}
    {{at('LR1',7)}}
    {% for i in range(2) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{vector('ADD.FIRST' if loop.first else 'ADD')}} ;;
    {{vector('ADD',scalar=cr.half)}} ; INC LR1 1 ;;
    {% endfor %}
    {{at('LR1',15)}}
    {% for i in range(2) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{vector('SUB',scalar=cr.half)}} ; INC LR1 1 ;;
    {% endfor %}
    {{at('LR1',7)}} {{save('LR1')}}
{% endmacro %}

    {{lut(cr.lut_rsqrt)}}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
    ADD LR3 LR2 LR2 ;;
    {{number('LR13',tiles)}}
    SET LR14 LR3 ;;
    INC LR14 128 ;;
norm_tile:
    SET LR6 LR5 ; ADD LR7 LR5 LR12 ;;
    LD.MULT R0 LR6 {{cr.s0}} ;;
    DEC LR7 1 ;;
    {% macro s0_residual() %}
    ADD LR1 LR6 LR6 ; LD.MULT R0 LR1 {{cr.s0lo}} ;;
    {{vector('ADD',sq)}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.s0lo}} ;;
    {{vector('ADD',sq)}}
    {%- endmacro %}
    {{vector('ADD.FIRST',sq)}} ;;
    {{s0_residual()}} ; BEQ LR6 LR7 mean_done ;;
mean_loop:
    LD.MULT R0 LR6 {{cr.s0}} ; INC LR6 1 ;;
    {{vector('ADD',sq)}} ;;
    {{s0_residual()}} ; BLT.S LR6 LR7 mean_loop ;;
mean_done:
    INC LR7 1 ;;
    {{average()}}
    {{at('LR1',18)}} {{save('LR1',3)}}
    SET LR6 LR5 ;;
    {{at('LR8',32)}}
center_loop:
    LD.MULT R0 LR6 {{cr.s0}} ; SET LR1 CR0 ;;
    {{vector('ADD.FIRST',sq)}} ;;
    {{s0_residual()}} ; INC LR6 1 ;;
    {{at('LR1',18)}}
    {% for i in range(3) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{vector('SUB')}} ; INC LR1 1 ;;
    {% endfor %}
    {{save('LR8',3)}}
    INC LR8 1 ; BLT.S LR6 LR7 center_loop ;;
    {{at('LR6',32)}}
    MULT.VE LR0 CR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
variance_loop:
    {% set slots = ['LR0','LR2','LR3'] %}
    {% for i in range(3) %}LD.MULT.CYCLIC LR6 {{cr.tmp}} {{slots[i]}}{% if i %} ; INC LR6 1{% endif %} ;;{% endfor %}
    INC LR6 1 ;;
    {% for i in range(3) %}
    MULT.RC.VS {{slots[i]}} 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
    {% endfor %}
    SET LR1 LR6 ;;
    DEC LR1 2 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{product('ADD')}} ;;
    {{product('ADD')}} ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
    {{product('ADD')}} ;;
    {{product('ADD')}} ;;
    {{product('ADD','LR2')}} ;;
    {{product('ADD','LR2')}} ; BLT.S LR6 LR8 variance_loop ;;
    {{average()}}
    {{at('LR1',1)}}
    LD.MULT R0 LR1 {{cr.aux}} ;;
    {{vector('ADD')}} ;;
    {{vector('MAX',scalar='CR0')}} ;;
    {{at('LR1',7)}} {{save('LR1',1,'rsqrt')}}
    {{at('LR1',5)}} {{save('LR1')}}
    {{at('LR1',8)}}
    {# Pad the initial one-piece seed with a zero residual. #}
    {{vector('ADD.FIRST',scalar='CR0')}} ; ACTIVATE.QUANTIZE identity {{f}} {{q}} {{cr.tmp}} LR1 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
refine_seed:
    {{refine()}}
    INC LR10 1 ; BLE.S LR10 CR0 refine_seed ;;
    {{at('LR1',7)}}
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR2 ; INC LR1 1 ;;
    {{at('LR6',32)}} {{at('LR9',43)}}
    SET LR11 CR0 ;;
affine_channel:
    {% for i in range(3) %}
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    {{product('ADD.FIRST' if loop.first else 'ADD')}} ; INC LR6 1 ;;
    {{product('ADD','LR2')}} ;;
    {% endfor %}
    {{at('LR1',13)}} {{save('LR1')}}
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR14 ;;
    {% for i in range(3) %}
    LD.MULT R0 LR9 {{cr.aux}} ;;
    MULT.RC.VE LR3 LR11 0 LR0 {{f}} {{q}} ; ACC.{{'ADD.FIRST' if loop.first else 'ADD'}} ; INC LR9 1 ;;
    MULT.RC.VE LR14 LR11 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
    {% endfor %}
    {% for i in range(3) %}
    LD.MULT R0 LR9 {{cr.aux}} ;;
    MULT.EE LR11 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ; INC LR9 1 ;;
    {% endfor %}
    SET LR1 LR6 ;;
    DEC LR1 3 ;;
    {{save('LR1',3)}}
    INC.MODP2 LR11 CR1 7 ; DEC LR9 6 ;;
    BNE LR11 CR0 affine_same_group ;;
    INC LR9 9 ;;
affine_same_group:
    BLT.S LR6 LR8 affine_channel ;;
    SET LR15 LR2 ; SET LR11 CR0 ;;
    BNE LR13 CR1 gather_token ;;
    {{at('LR15',(s0_m-1)%128+1)}}
gather_token:
    {{at('LR6',32)}}
gather_chunk:
    SET LR1 CR0 ;;
gather_channel:
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR11 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM.FIRST LR1 {{cr.work_qf}}.H ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR11 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM LR1 {{cr.work_qf}}.H ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.EE LR11 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM LR1 {{cr.work_qf}}.H ; INC LR6 1 ;;
    INC LR1 1 ; BEQ LR6 LR8 gather_last ;;
    BLT.S LR1 LR2 gather_channel ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{f}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
    INC LR4 1 ; B gather_chunk ;;
gather_last:
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
    INC LR4 1 ; INC LR11 1 ;;
    BLT.S LR11 LR15 gather_token ;;
    SET LR5 LR7 ; DEC LR13 1 ; BNE LR13 CR1 norm_tile ;;
finish:
    HALT ;;
