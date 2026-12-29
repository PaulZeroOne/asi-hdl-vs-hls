// written by vectors/gen_vectors.py: b1..b3 with 21 fraction bits, b0 - logit(threshold) with 39
function signed [23:0] weight(input [2:0] m, input [1:0] n);
    case ({m, n})
        5'd0: weight = -24'sd3670016;
        5'd1: weight = 24'sd2390753;
        5'd2: weight = 24'sd1174405;
        5'd4: weight = -24'sd6270484;
        5'd5: weight = 24'sd2537554;
        5'd6: weight = 24'sd1447035;
        5'd8: weight = -24'sd3649044;
        5'd9: weight = 24'sd1342177;
        5'd10: weight = 24'sd838861;
        5'd12: weight = -24'sd3670016;
        5'd13: weight = 24'sd2390753;
        5'd14: weight = 24'sd1174405;
        5'd16: weight = -24'sd6270484;
        5'd17: weight = 24'sd2537554;
        5'd18: weight = 24'sd1447035;
        5'd20: weight = -24'sd3649044;
        5'd21: weight = 24'sd1342177;
        5'd22: weight = 24'sd838861;
        default: weight = 24'sd0;
    endcase
endfunction
function signed [47:0] offset(input [2:0] m);
    case (m)
        3'd0: offset = -48'sd2672741679857;
        3'd1: offset = -48'sd3570959994872;
        3'd2: offset = -48'sd2240550925263;
        3'd3: offset = -48'sd2672741679857;
        3'd4: offset = -48'sd3570959994872;
        3'd5: offset = -48'sd2419453781872;
        default: offset = 48'sd0;
    endcase
endfunction
